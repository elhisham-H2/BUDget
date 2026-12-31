import SwiftUI
import MapKit
import CoreLocation

// MARK: - Place value

/// A transaction's place. The name and coordinates always travel together so a
/// renamed or replaced place can never keep the previous place's coordinates.
struct PlaceSelection: Equatable {
    private(set) var name: String = ""
    private(set) var latitude: Double?
    private(set) var longitude: Double?

    init(name: String = "", latitude: Double? = nil, longitude: Double? = nil) {
        self.name = name
        // Only keep coordinates as a complete, valid pair.
        if let latitude, let longitude,
           CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    /// A typed name with no map location (works offline or with location off).
    static func named(_ name: String) -> PlaceSelection { PlaceSelection(name: name) }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isEmpty: Bool { trimmedName.isEmpty && coordinate == nil }

    /// Name to save on a transaction (falls back to coordinates for an unnamed pin).
    var storedName: String? {
        if !trimmedName.isEmpty { return trimmedName }
        guard let latitude, let longitude else { return nil }
        return String(format: "%.4f, %.4f", latitude, longitude)
    }

    func hasSameCoordinate(as other: CLLocationCoordinate2D) -> Bool {
        latitude == other.latitude && longitude == other.longitude
    }
}

// MARK: - Search model

struct PlaceSearchResult: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let distance: CLLocationDistance?
    let relevanceScore: Double
    let isSavedSpot: Bool

    init(
        name: String,
        address: String,
        latitude: Double,
        longitude: Double,
        distance: CLLocationDistance?,
        relevanceScore: Double = 1.0,
        isSavedSpot: Bool = false
    ) {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.distance = distance
        self.relevanceScore = relevanceScore
        self.isSavedSpot = isSavedSpot
    }

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var selection: PlaceSelection { PlaceSelection(name: name, latitude: latitude, longitude: longitude) }
}

/// Live place suggestions (MKLocalSearchCompleter) plus typo-tolerant fuzzy spot search (MKLocalSearch + visited spots).
@MainActor
@Observable
final class PlaceSearchModel: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var results: [PlaceSearchResult] = []
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var correctedQueryLabel: String?
    private(set) var isSearching = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let completer = MKLocalSearchCompleter()
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var origin: CLLocation?
    @ObservationIgnored private var knownSpots: [VisitedPlace] = []
    @ObservationIgnored private var currentQuery = ""

    /// Search radius used to bias results toward where you are.
    private let searchRadius: CLLocationDistance = 25_000

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.pointOfInterest, .address]
        completer.pointOfInterestFilter = .includingAll
    }

    /// Completer suggestions that aren't already shown as a resolved result.
    var extraSuggestions: [MKLocalSearchCompletion] {
        let names = Set(results.map { $0.name.lowercased() })
        return Array(suggestions.filter { !names.contains($0.title.lowercased()) }.prefix(6))
    }

    func update(query: String, near location: CLLocation?, knownSpots: [VisitedPlace] = []) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        currentQuery = trimmed
        origin = location
        self.knownSpots = knownSpots
        searchTask?.cancel()

        guard !trimmed.isEmpty else {
            completer.cancel()
            results = []
            suggestions = []
            correctedQueryLabel = nil
            errorMessage = nil
            isSearching = false
            return
        }

        let plan = SmartPlaceSearchEngine.suggestionPlan(
            for: trimmed,
            customSpotNames: knownSpots.map(\.name)
        )
        correctedQueryLabel = plan.correctedLabel

        if let region = searchRegion { completer.region = region }
        completer.queryFragment = plan.correctedLabel ?? trimmed

        // Surface matching local visited spots immediately while MapKit resolves
        let localMatches = matchedVisitedSpots(for: trimmed, plan: plan)
        if !localMatches.isEmpty {
            results = localMatches
        }

        // Debounce the full search so typing doesn't flood MapKit with requests.
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await self?.runSearch(trimmed, plan: plan)
        }
    }

    /// Resolves a tapped suggestion into concrete places, nearest first.
    func resolve(_ completion: MKLocalSearchCompletion) async -> [PlaceSearchResult] {
        let request = MKLocalSearch.Request(completion: completion)
        if let region = searchRegion { request.region = region }
        do {
            let response = try await MKLocalSearch(request: request).start()
            errorMessage = nil
            return sortedResults(from: response.mapItems, query: completion.title, expandedQueries: [completion.title])
        } catch {
            errorMessage = Self.offlineMessage
            return []
        }
    }

    /// Best-effort name for a coordinate (nil when offline).
    static func placeName(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location),
              let item = try? await request.mapItems.first else { return nil }
        let candidates = [item.name, item.address?.shortAddress]
        return candidates.compactMap { $0 }.first { !$0.isEmpty }
    }

    static let offlineMessage = "Place search isn't available right now. You can still use the name you typed."

    private var searchRegion: MKCoordinateRegion? {
        guard let origin else { return nil }
        return MKCoordinateRegion(center: origin.coordinate, latitudinalMeters: searchRadius, longitudinalMeters: searchRadius)
    }

    private func matchedVisitedSpots(
        for rawQuery: String,
        plan: (correctedLabel: String?, expandedQueries: [String])
    ) -> [PlaceSearchResult] {
        knownSpots.compactMap { spot in
            let score = max(
                SmartPlaceSearchEngine.fuzzyScore(query: rawQuery, candidate: spot.name),
                plan.correctedLabel.map { SmartPlaceSearchEngine.fuzzyScore(query: $0, candidate: spot.name) } ?? 0
            )
            guard score >= 0.58 else { return nil }
            let loc = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
            let dist = origin.map { $0.distance(from: loc) }
            return PlaceSearchResult(
                name: spot.name,
                address: "Visited \(spot.visits)× before",
                latitude: spot.latitude,
                longitude: spot.longitude,
                distance: dist,
                relevanceScore: score + 0.08,
                isSavedSpot: true
            )
        }
        .sorted { ($0.relevanceScore, -($0.distance ?? 99_999)) > ($1.relevanceScore, -($1.distance ?? 99_999)) }
    }

    private func runSearch(_ query: String, plan: (correctedLabel: String?, expandedQueries: [String])) async {
        isSearching = true
        let queries = Array(plan.expandedQueries.prefix(2))
        var collectedItems: [MKMapItem] = []
        var lastError: Error?

        for candidateQuery in queries {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = candidateQuery
            request.resultTypes = [.pointOfInterest, .address]
            request.pointOfInterestFilter = .includingAll
            if let region = searchRegion { request.region = region }

            do {
                let response = try await MKLocalSearch(request: request).start()
                collectedItems.append(contentsOf: response.mapItems)
                if collectedItems.count >= 12 { break }
            } catch {
                lastError = error
            }
        }

        guard query == currentQuery else { return }
        let localMatches = matchedVisitedSpots(for: query, plan: plan)
        let remoteMatches = sortedResults(from: collectedItems, query: query, expandedQueries: queries)

        if remoteMatches.isEmpty && localMatches.isEmpty {
            results = []
            errorMessage = lastError != nil ? Self.offlineMessage : nil
        } else {
            results = mergeAndDedupe(local: localMatches, remote: remoteMatches)
            errorMessage = nil
        }
        isSearching = false
    }

    private func mergeAndDedupe(local: [PlaceSearchResult], remote: [PlaceSearchResult]) -> [PlaceSearchResult] {
        var combined = local
        for item in remote {
            let itemLoc = CLLocation(latitude: item.latitude, longitude: item.longitude)
            let isDup = combined.contains { existing in
                let sameName = SmartPlaceSearchEngine.normalize(existing.name) == SmartPlaceSearchEngine.normalize(item.name)
                let dist = CLLocation(latitude: existing.latitude, longitude: existing.longitude).distance(from: itemLoc)
                return sameName && dist < 120
            }
            if !isDup {
                combined.append(item)
            }
        }
        return Array(combined.sorted { lhs, rhs in
            let lRank = lhs.relevanceScore - min((lhs.distance ?? 5_000) / 80_000, 0.35)
            let rRank = rhs.relevanceScore - min((rhs.distance ?? 5_000) / 80_000, 0.35)
            if abs(lRank - rRank) > 0.08 {
                return lRank > rRank
            }
            return (lhs.distance ?? .greatestFiniteMagnitude) < (rhs.distance ?? .greatestFiniteMagnitude)
        }.prefix(20))
    }

    private func sortedResults(from items: [MKMapItem], query: String, expandedQueries: [String]) -> [PlaceSearchResult] {
        let mapped = items.map { item -> PlaceSearchResult in
            let location = item.location
            let address = item.addressRepresentations?.fullAddress(includingRegion: false, singleLine: true)
                ?? item.address?.shortAddress
                ?? ""
            let name = item.name ?? address
            var score = SmartPlaceSearchEngine.fuzzyScore(query: query, candidate: name)
            for expanded in expandedQueries {
                score = max(score, SmartPlaceSearchEngine.fuzzyScore(query: expanded, candidate: name) * 0.98)
            }
            return PlaceSearchResult(
                name: name,
                address: address,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                distance: origin.map { $0.distance(from: location) },
                relevanceScore: score
            )
        }
        return mapped.sorted { lhs, rhs in
            let lRank = lhs.relevanceScore - min((lhs.distance ?? 5_000) / 80_000, 0.35)
            let rRank = rhs.relevanceScore - min((rhs.distance ?? 5_000) / 80_000, 0.35)
            if abs(lRank - rRank) > 0.08 {
                return lRank > rRank
            }
            return (lhs.distance ?? .greatestFiniteMagnitude) < (rhs.distance ?? .greatestFiniteMagnitude)
        }
    }

    // MARK: MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        suggestions = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        suggestions = []
    }
}

// MARK: - Inline field

/// The location row used when adding or confirming a transaction. Tap to open the place picker.
struct PlacePickerField: View {
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var locationService = LocationService.shared
    @Binding var place: PlaceSelection
    var placeholder: String = "Location / Neighborhood"

    @State private var showingPicker = false
    @State private var locationMessage: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: place.coordinate != nil ? "location.fill" : "location")
                .foregroundStyle(place.coordinate != nil ? store.activeAccent.inkHighlight : .secondary)

            Button {
                showingPicker = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.trimmedName.isEmpty ? placeholder : place.trimmedName)
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(place.trimmedName.isEmpty ? .secondary : H2Theme.primaryText)
                        .lineLimit(1)
                    if place.coordinate != nil {
                        Text("Pinned on map")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(place.trimmedName.isEmpty ? "Choose location" : "Location: \(place.trimmedName)")

            if !place.isEmpty {
                Button {
                    place = PlaceSelection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear location")
            }

            Button {
                Task { await useCurrentLocation() }
            } label: {
                if locationService.isLocating {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Label("GPS", systemImage: "location.viewfinder")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(store.activeAccent.primary.opacity(0.28))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .clipShape(Capsule())
                }
            }
            .buttonStyle(.plain)
            .disabled(locationService.isLocating)
            .accessibilityLabel("Use current location")
        }
        .sheet(isPresented: $showingPicker) {
            PlacePickerSheet(place: $place)
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
        }
        .alert("Location Unavailable", isPresented: Binding(
            get: { locationMessage != nil },
            set: { if !$0 { locationMessage = nil } }
        )) {
            Button("OK", role: .cancel) { locationMessage = nil }
        } message: {
            Text(locationMessage ?? "")
        }
    }

    private func useCurrentLocation() async {
        if let current = await LocationService.shared.captureCurrentPlace() {
            place = PlaceSelection(name: current.name, latitude: current.latitude, longitude: current.longitude)
        } else {
            locationMessage = "BUDget couldn't get your location. Turn on Location Services for BUDget in Settings, or tap the location field to search or type a place."
        }
    }
}

// MARK: - Picker sheet

struct PlacePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var locationService = LocationService.shared
    @Binding var place: PlaceSelection

    @State private var search = PlaceSearchModel()
    @State private var query = ""
    @State private var isSearchPresented = false
    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var resolvingSuggestionID: String?
    @State private var placeChangeToken = 0
    @State private var message: String?

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                mapView
                    .frame(height: 230)

                List {
                    selectionSection
                    if !trimmedQuery.isEmpty {
                        searchSections
                    }
                }
                .h2HideScrollBackground()
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Choose Place")
            .h2InlineNavigationTitle()
            #if os(iOS)
            .searchable(text: $query, isPresented: $isSearchPresented, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search places")
            #else
            .searchable(text: $query, isPresented: $isSearchPresented, prompt: "Search places")
            #endif
            .onSubmit(of: .search) {
                if let nearest = search.results.first {
                    choose(nearest)
                } else if !trimmedQuery.isEmpty {
                    useTypedName()
                }
            }
            .onChange(of: query) { _, newValue in
                search.update(
                    query: newValue,
                    near: locationService.currentLocation,
                    knownSpots: VisitedPlace.from(store.transactions)
                )
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                }
            }
            .onAppear {
                locationService.requestPermissionIfNeeded()
                if let coordinate = place.coordinate {
                    cameraPosition = .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800))
                }
            }
        }
    }

    // MARK: Map

    private var mapView: some View {
        MapReader { proxy in
            Map(position: $cameraPosition) {
                UserAnnotation()
                if let coordinate = place.coordinate {
                    Marker(place.trimmedName.isEmpty ? "Pinned" : place.trimmedName, systemImage: "mappin", coordinate: coordinate)
                        .tint(store.activeAccent.primary)
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .onTapGesture { point in
                guard let coordinate = proxy.convert(point, from: .local) else { return }
                Task { await dropPin(at: coordinate) }
            }
        }
        .overlay(alignment: .bottomLeading) {
            Text("Tap the map to move the pin")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(8)
                .allowsHitTesting(false)
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var selectionSection: some View {
        Section {
            if place.isEmpty {
                Text("No place chosen")
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.trimmedName.isEmpty ? "Pinned location" : place.trimmedName)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text(place.coordinate != nil ? "Pinned on map" : "Name only — no map location")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                Task { await useCurrentLocation() }
            } label: {
                HStack {
                    Label("Use Current Location", systemImage: "location.fill")
                    if locationService.isLocating {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(locationService.isLocating)

            if !place.isEmpty {
                Button(role: .destructive) {
                    apply(PlaceSelection())
                } label: {
                    Label("Clear Location", systemImage: "xmark.circle")
                }
            }

            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    @ViewBuilder
    private var searchSections: some View {
        Section {
            Button {
                useTypedName()
            } label: {
                Label("Use “\(trimmedQuery)” without a map location", systemImage: "character.cursor.ibeam")
            }
        }
        .listRowBackground(H2Theme.obsidianSurface)

        if let corrected = search.correctedQueryLabel {
            Section {
                Label("Showing spots for “\(corrected)”", systemImage: "wand.and.stars")
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }

        if !search.results.isEmpty {
            Section(locationService.currentLocation != nil ? "Nearest & Best Matches" : "Matches") {
                ForEach(search.results) { result in
                    Button { choose(result) } label: { resultRow(result) }
                        .buttonStyle(.plain)
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)
        } else if search.isSearching {
            Section {
                HStack {
                    ProgressView()
                    Text("Searching…").foregroundStyle(.secondary)
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }

        let extras = search.extraSuggestions
        if !extras.isEmpty {
            Section("Suggestions") {
                ForEach(extras, id: \.self) { completion in
                    Button {
                        Task { await choose(completion) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(completion.title)
                                    .foregroundStyle(H2Theme.primaryText)
                                if !completion.subtitle.isEmpty {
                                    Text(completion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if resolvingSuggestionID == suggestionID(completion) {
                                ProgressView()
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }

        if let error = search.errorMessage, search.results.isEmpty {
            Section {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
    }

    private func resultRow(_ result: PlaceSearchResult) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: result.isSavedSpot ? "clock.arrow.circlepath" : "mappin.circle.fill")
                .foregroundStyle(result.isSavedSpot ? .orange : store.activeAccent.inkHighlight)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(result.name)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(H2Theme.primaryText)
                    if result.isSavedSpot {
                        Text("Your Spot")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.2))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }
                if !result.address.isEmpty {
                    Text(result.address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if let distance = result.distance {
                Text(Measurement(value: distance, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: Actions

    /// Every change goes through here so a slower reverse-geocode can't overwrite a newer choice.
    private func apply(_ newPlace: PlaceSelection) {
        placeChangeToken += 1
        message = nil
        place = newPlace
        if let coordinate = newPlace.coordinate {
            withAnimation {
                cameraPosition = .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800))
            }
        }
    }

    private func choose(_ result: PlaceSearchResult) {
        apply(result.selection)
        endSearch()
    }

    private func choose(_ completion: MKLocalSearchCompletion) async {
        let id = suggestionID(completion)
        resolvingSuggestionID = id
        let resolved = await search.resolve(completion)
        guard resolvingSuggestionID == id else { return }
        resolvingSuggestionID = nil
        if let best = resolved.first {
            choose(best)
        } else {
            message = PlaceSearchModel.offlineMessage
        }
    }

    private func useTypedName() {
        guard !trimmedQuery.isEmpty else { return }
        apply(.named(trimmedQuery))
        endSearch()
    }

    private func endSearch() {
        query = ""
        isSearchPresented = false
    }

    private func useCurrentLocation() async {
        let token = placeChangeToken
        guard let current = await locationService.captureCurrentPlace() else {
            message = "Your location isn't available. Turn on Location Services for BUDget in Settings, or search or type a place name."
            return
        }
        // Ignore if you picked something else while waiting.
        guard token == placeChangeToken else { return }
        apply(PlaceSelection(name: current.name, latitude: current.latitude, longitude: current.longitude))
    }

    private func dropPin(at coordinate: CLLocationCoordinate2D) async {
        apply(PlaceSelection(name: "Dropped Pin", latitude: coordinate.latitude, longitude: coordinate.longitude))
        let token = placeChangeToken
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let name = await PlaceSearchModel.placeName(for: location),
              token == placeChangeToken, place.hasSameCoordinate(as: coordinate) else { return }
        place = PlaceSelection(name: name, latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    private func suggestionID(_ completion: MKLocalSearchCompletion) -> String {
        completion.title + "|" + completion.subtitle
    }
}
