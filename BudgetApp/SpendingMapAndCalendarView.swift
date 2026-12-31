import SwiftUI
#if canImport(MapKit)
import MapKit
#endif

// MARK: - Spending Map View (CoreLocation + MapKit)

struct SpendingMapView: View {
    private enum MapSpotFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case mySpots = "My Spots"
        case coffee = "Food & Coffee"
        case groceries = "Groceries"
        case gas = "Gas"
        case shopping = "Shopping"
        case community = "Masjid"
        case fun = "Fun"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .all: return "sparkles"
            case .mySpots: return "mappin.and.ellipse"
            case .coffee: return "cup.and.saucer.fill"
            case .groceries: return "cart.fill"
            case .gas: return "fuelpump.fill"
            case .shopping: return "bag.fill"
            case .community: return "moon.stars.fill"
            case .fun: return "ticket.fill"
            }
        }

        var defaultSearchQuery: String? {
            switch self {
            case .all, .mySpots: return nil
            case .coffee: return "Coffee & Restaurants"
            case .groceries: return "Grocery Store"
            case .gas: return "Gas Station"
            case .shopping: return "Shopping"
            case .community: return "Mosque"
            case .fun: return "Park & Fun"
            }
        }
    }

    private struct IdentifiedPlaceSelection: Identifiable {
        let id = UUID()
        let place: PlaceSelection
    }

    @EnvironmentObject var store: AppDataStore
    @StateObject private var locationService = LocationService.shared

    @State private var searchText = ""
    @State private var activeFilter: MapSpotFilter = .all
    @State private var searchModel = PlaceSearchModel()
    @State private var selectedTx: AppTransaction?
    @State private var selectedSpot: PlaceSearchResult?
    @State private var hasCenteredOnUser = false
    @State private var spotToLog: PlaceSelection?
    @State private var showsSearchThisArea = false
    #if canImport(MapKit)
    @State private var cameraPosition: MapCameraPosition = .userLocation(followsHeading: false, fallback: .automatic)
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var lastSearchCenter: CLLocation?
    #endif

    private var filteredGeotaggedTransactions: [AppTransaction] {
        let all = store.geotaggedTransactions
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            return activeFilter == .all || activeFilter == .mySpots ? all : []
        }
        let plan = SmartPlaceSearchEngine.suggestionPlan(for: q, customSpotNames: all.map(\.title))
        return all.filter { tx in
            let candidate = [tx.title, tx.locationName ?? ""].joined(separator: " ")
            let score = max(
                SmartPlaceSearchEngine.fuzzyScore(query: q, candidate: candidate),
                plan.correctedLabel.map { SmartPlaceSearchEngine.fuzzyScore(query: $0, candidate: candidate) } ?? 0
            )
            return score >= 0.56
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                // Interactive Typo-Tolerant Search Bar + Locate/Log Controls
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            TextField(store.l("Search any place, cafe, store…"), text: $searchText)
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
                                .submitLabel(.search)
                                .onSubmit {
                                    triggerMapSearch(query: searchText, selectBest: true)
                                }
                            if !searchText.isEmpty {
                                Button {
                                    searchText = ""
                                    selectedSpot = nil
                                    if activeFilter == .all || activeFilter == .mySpots {
                                        searchModel.update(query: "", near: nil)
                                    } else if let q = activeFilter.defaultSearchQuery {
                                        triggerMapSearch(query: q, selectBest: false)
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Button {
                            Task { await focusOnCurrentLocation(forceRecenter: true) }
                        } label: {
                            if locationService.isLocating {
                                ProgressView()
                                    .frame(width: 24, height: 24)
                            } else {
                                Image(systemName: "location.fill")
                                    .font(.subheadline.bold())
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                        .accessibilityLabel(store.l("Locate"))

                        Button {
                            if let spot = selectedSpot {
                                spotToLog = spot.selection
                            } else if let tx = selectedTx {
                                spotToLog = PlaceSelection(name: tx.locationName ?? tx.title, latitude: tx.latitude, longitude: tx.longitude)
                            } else {
                                store.shouldOpenAddTransaction = true
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.subheadline.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(store.activeAccent.inkHighlight)
                        .accessibilityLabel(store.l("Log Spend"))
                    }

                    if let corrected = searchModel.correctedQueryLabel, !searchText.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "wand.and.stars")
                                .font(.caption.bold())
                            Text("Showing spots for “\(corrected)”")
                                .font(.caption.bold())
                            Spacer()
                            if searchModel.isSearching {
                                ProgressView().scaleEffect(0.75)
                            }
                        }
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    } else if searchModel.isSearching {
                        HStack(spacing: 6) {
                            ProgressView().scaleEffect(0.75)
                            Text(store.l("Searching nearby spots…"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    } else {
                        HStack {
                            Image(systemName: locationService.isAuthorized ? "location.fill" : "location.slash.fill")
                                .font(.caption2)
                                .foregroundStyle(locationService.isAuthorized ? store.activeAccent.inkHighlight : .orange)
                            Text("\(store.geotaggedTransactions.count) \(store.l("Saved Pins")) • \(locationStatusSubtitle)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                // Category Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MapSpotFilter.allCases) { filter in
                            let isSelected = activeFilter == filter
                            Button {
                                activeFilter = filter
                                selectedTx = nil
                                selectedSpot = nil
                                if let q = filter.defaultSearchQuery {
                                    triggerMapSearch(query: q, selectBest: false)
                                } else if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    triggerMapSearch(query: searchText, selectBest: false)
                                } else {
                                    searchModel.update(query: "", near: nil)
                                }
                            } label: {
                                Label(store.l(filter.rawValue), systemImage: filter.icon)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(isSelected ? store.activeAccent.primary : H2Theme.obsidianSurface, in: Capsule())
                                    .foregroundStyle(isSelected ? Color.white : H2Theme.primaryText)
                                    .overlay(Capsule().stroke(isSelected ? store.activeAccent.inkHighlight : H2Theme.subtleStroke, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                #if canImport(MapKit)
                ZStack(alignment: .top) {
                    Map(position: $cameraPosition) {
                        UserAnnotation()

                        // User's logged geotagged purchase pins
                        ForEach(filteredGeotaggedTransactions) { tx in
                            if let lat = tx.latitude, let lon = tx.longitude {
                                Annotation(
                                    tx.title,
                                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)
                                ) {
                                    let isSelected = selectedTx?.id == tx.id
                                    Button {
                                        selectedSpot = nil
                                        selectedTx = tx
                                        centerCamera(on: CLLocationCoordinate2D(latitude: lat, longitude: lon), spanDelta: 0.012)
                                    } label: {
                                        VStack(spacing: 2) {
                                            Text(tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                                .font(.system(size: 11, weight: .black, design: .rounded))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 3)
                                                .background(isSelected ? Color.green : store.activeAccent.primary)
                                                .clipShape(Capsule())

                                            Image(systemName: "mappin.circle.fill")
                                                .font(isSelected ? .title2 : .title3)
                                                .foregroundStyle(isSelected ? Color.green : store.activeAccent.inkHighlight)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Searched / Discovered POI Spot Pins
                        ForEach(searchModel.results) { spot in
                            Annotation(spot.name, coordinate: spot.coordinate) {
                                let isSelected = selectedSpot?.id == spot.id
                                Button {
                                    selectedTx = nil
                                    selectedSpot = spot
                                    centerCamera(on: spot.coordinate, spanDelta: 0.012)
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(spot.name)
                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                            .lineLimit(1)
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(isSelected ? Color.orange : (spot.isSavedSpot ? Color.purple : Color.teal))
                                            .clipShape(Capsule())

                                        Image(systemName: spot.isSavedSpot ? "star.circle.fill" : "fork.knife.circle.fill")
                                            .font(isSelected ? .title2 : .title3)
                                            .foregroundStyle(isSelected ? Color.orange : (spot.isSavedSpot ? Color.purple : Color.teal))
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .mapStyle(.standard(elevation: .realistic))
                    .onMapCameraChange(frequency: .onEnd) { context in
                        visibleRegion = context.region
                        let activeQuery = effectiveMapQuery
                        if !activeQuery.isEmpty, let lastCenter = lastSearchCenter {
                            let newCenter = CLLocation(latitude: context.region.center.latitude, longitude: context.region.center.longitude)
                            showsSearchThisArea = newCenter.distance(from: lastCenter) > 800
                        }
                    }
                    #if !os(tvOS) && !os(watchOS)
                    .mapControls {
                        MapUserLocationButton()
                        MapCompass()
                        MapScaleView()
                    }
                    #endif
                    .frame(minHeight: 310, maxHeight: 390)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1)
                    )

                    if showsSearchThisArea && !effectiveMapQuery.isEmpty {
                        Button {
                            showsSearchThisArea = false
                            triggerMapSearch(query: effectiveMapQuery, selectBest: false, customCenter: visibleRegion.map { CLLocation(latitude: $0.center.latitude, longitude: $0.center.longitude) })
                        } label: {
                            Label(store.l("Search This Area"), systemImage: "arrow.clockwise")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        .padding(.top, 10)
                    }
                }
                #endif

                // Selected Spot / Transaction Interactive Inspector Card
                if let selectedSpot {
                    spotInspectorCard(for: selectedSpot)
                } else if let selectedTx {
                    transactionInspectorCard(for: selectedTx)
                } else if !searchModel.results.isEmpty {
                    // Horizontal clickable cards of discovered places
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(searchModel.results.prefix(12)) { spot in
                                Button {
                                    selectedTx = nil
                                    selectedSpot = spot
                                    centerCamera(on: spot.coordinate, spanDelta: 0.012)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 5) {
                                            Image(systemName: spot.isSavedSpot ? "star.fill" : "mappin.circle.fill")
                                                .font(.caption.bold())
                                                .foregroundStyle(spot.isSavedSpot ? .orange : .teal)
                                            Text(spot.name)
                                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                                .foregroundStyle(H2Theme.primaryText)
                                                .lineLimit(1)
                                        }
                                        if !spot.address.isEmpty {
                                            Text(spot.address)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        if let distance = spot.distance {
                                            Text(Measurement(value: distance, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road)))
                                                .font(.caption2.bold())
                                                .foregroundStyle(store.activeAccent.inkHighlight)
                                        }
                                    }
                                    .frame(width: 190, alignment: .leading)
                                    .padding(12)
                                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else if store.geotaggedTransactions.isEmpty {
                    Text(store.l("Search any spot above, tap a category chip, or enable Auto-Tag Location to pin purchases on the map."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer(minLength: 80)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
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
        .task {
            await focusOnCurrentLocation(forceRecenter: false)
        }
        .onChange(of: searchText) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if let q = activeFilter.defaultSearchQuery {
                    triggerMapSearch(query: q, selectBest: false)
                } else {
                    searchModel.update(query: "", near: nil)
                }
            } else {
                triggerMapSearch(query: trimmed, selectBest: false)
            }
        }
        .onChange(of: searchModel.results.first?.id) { _, _ in
            if !searchText.isEmpty, let first = searchModel.results.first, selectedSpot == nil {
                centerCamera(on: first.coordinate, spanDelta: 0.03)
            }
        }
        .onChange(of: locationService.currentLocation) { _, newLocation in
            guard let newLocation, !hasCenteredOnUser else { return }
            centerCamera(on: newLocation.coordinate)
        }
        .onDisappear {
            locationService.stopLiveTracking()
        }
    }

    private var effectiveMapQuery: String {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (activeFilter.defaultSearchQuery ?? "") : trimmed
    }

    private func triggerMapSearch(query: String, selectBest: Bool, customCenter: CLLocation? = nil) {
        #if canImport(MapKit)
        let regionCenter = visibleRegion.map { CLLocation(latitude: $0.center.latitude, longitude: $0.center.longitude) }
        let center = customCenter ?? regionCenter ?? locationService.currentLocation
        lastSearchCenter = center
        showsSearchThisArea = false
        #else
        let center = customCenter ?? locationService.currentLocation
        #endif
        searchModel.update(
            query: query,
            near: center,
            knownSpots: VisitedPlace.from(store.transactions)
        )
        if selectBest, let first = searchModel.results.first {
            selectedSpot = first
            centerCamera(on: first.coordinate, spanDelta: 0.015)
        }
    }

    private func spotInspectorCard(for spot: PlaceSearchResult) -> some View {
        let known = VisitedPlace.from(store.transactions).first {
            SmartPlaceSearchEngine.fuzzyScore(query: spot.name, candidate: $0.name) >= 0.78
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(spot.name)
                        .font(.headline.bold())
                        .foregroundStyle(H2Theme.primaryText)
                    if !spot.address.isEmpty {
                        Text(spot.address)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let known {
                        Text("\(known.visits)× visited • Avg \(store.money(known.average))")
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
                Spacer()
                Button {
                    selectedSpot = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    spotToLog = spot.selection
                } label: {
                    Label(store.l("Log Spend Here"), systemImage: "plus.circle.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)

                #if canImport(MapKit)
                Menu {
                    Button(store.l("Apple Maps"), systemImage: "map.fill") {
                        let item = MKMapItem(location: CLLocation(latitude: spot.latitude, longitude: spot.longitude), address: nil)
                        item.name = spot.name
                        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                    }
                    if let url = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(spot.latitude),\(spot.longitude)") {
                        Link(destination: url) { Label(store.l("Google Maps"), systemImage: "globe") }
                    }
                } label: {
                    Label(store.l("Directions"), systemImage: "arrow.triangle.turn.up.right.circle.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
                #endif
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent, glow: 0.16)
    }

    private func transactionInspectorCard(for tx: AppTransaction) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tx.title)
                        .font(.headline.bold())
                        .foregroundStyle(H2Theme.primaryText)
                    Text(tx.locationName ?? "Pinned Location")
                        .font(.caption)
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                Spacer()
                Text(tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                    .font(.title3.bold())
                    .foregroundStyle(H2Theme.primaryText)
                Button {
                    selectedTx = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if let lat = tx.latitude, let lon = tx.longitude {
                HStack(spacing: 10) {
                    Button {
                        spotToLog = PlaceSelection(name: tx.locationName ?? tx.title, latitude: lat, longitude: lon)
                    } label: {
                        Label(store.l("Log Again Here"), systemImage: "plus.circle.fill")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)

                    #if canImport(MapKit)
                    Button {
                        let item = MKMapItem(location: CLLocation(latitude: lat, longitude: lon), address: nil)
                        item.name = tx.locationName ?? tx.title
                        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                    } label: {
                        Label(store.l("Directions"), systemImage: "arrow.triangle.turn.up.right.circle.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
                    #endif
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var locationStatusSubtitle: String {
        if !locationService.currentPlaceName.isEmpty {
            return "Near \(locationService.currentPlaceName)"
        }
        if let loc = locationService.currentLocation {
            return String(format: "GPS: %.4f, %.4f", loc.coordinate.latitude, loc.coordinate.longitude)
        }
        if locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted {
            return "Location off in Settings"
        }
        return "Locating neighborhood…"
    }

    private func focusOnCurrentLocation(forceRecenter: Bool) async {
        locationService.requestPermissionIfNeeded()
        locationService.startLiveTracking()
        if let current = locationService.currentLocation, (forceRecenter || !hasCenteredOnUser) {
            centerCamera(on: current.coordinate)
        }
        if let captured = await locationService.captureCurrentPlace() {
            if forceRecenter || !hasCenteredOnUser {
                centerCamera(on: CLLocationCoordinate2D(latitude: captured.latitude, longitude: captured.longitude))
            }
        }
    }

    private func centerCamera(on coordinate: CLLocationCoordinate2D, spanDelta: Double = 0.025) {
        #if canImport(MapKit)
        hasCenteredOnUser = true
        withAnimation(.easeInOut(duration: 0.55)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta)
                )
            )
        }
        #endif
    }
}

// MARK: - Financial Calendar & Streak View

struct FinancialCalendarView: View {
    @EnvironmentObject var store: AppDataStore
    @State private var selectedDay: Int = Calendar.current.component(.day, from: Date())

    private var daysInMonth: Int {
        store.daysInCurrentMonth
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                // Streaks & Challenges Header
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("NO-SPEND DAYS")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text("\(store.noSpendDaysThisMonth) Days")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("UNPAID BILLS")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(H2Theme.notice)
                        Text("\(store.upcomingUnpaidBills.count) Left")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                }

                // Interactive Day Grid
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                    ForEach(1...daysInMonth, id: \.self) { day in
                        let hasDueBill = store.monthlyBills.contains { $0.dayOfMonth == day && !$0.isPaidThisMonth }
                        let hasSpend = transactionsForDay(day).contains { $0.type == .expense }
                        let isSelected = selectedDay == day

                        Button {
                            selectedDay = day
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(day)")
                                    .font(.system(size: 13, weight: isSelected ? .black : .semibold, design: .rounded))
                                    .foregroundStyle(isSelected ? .white : .primary)

                                HStack(spacing: 3) {
                                    if hasDueBill {
                                        Circle().fill(.orange).frame(width: 5, height: 5)
                                    }
                                    if hasSpend {
                                        Circle().fill(store.activeAccent.inkHighlight).frame(width: 5, height: 5)
                                    }
                                }
                                .frame(height: 6)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(isSelected ? store.activeAccent.primary : H2Theme.obsidianSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(day == store.currentDayOfMonth ? store.activeAccent.inkHighlight : .clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

                // Selected Day Details
                VStack(alignment: .leading, spacing: 10) {
                    Text("DAY \(selectedDay) SCHEDULE & ACTIVITY")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)

                    let dueBills = store.monthlyBills.filter { $0.dayOfMonth == selectedDay }
                    let dayTxs = transactionsForDay(selectedDay)

                    if dueBills.isEmpty && dayTxs.isEmpty {
                        Text("Clean day — no bills due or expenses logged.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(dueBills) { bill in
                        HStack {
                            Image(systemName: bill.iconName)
                                .foregroundStyle(H2Theme.notice)
                            Text("Bill Due: \(bill.name)")
                                .font(.subheadline.bold())
                                .foregroundStyle(H2Theme.primaryText)
                            Spacer()
                            Text(bill.netAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.subheadline.bold())
                                .foregroundStyle(bill.isPaidThisMonth ? .green : .orange)
                        }
                    }

                    ForEach(dayTxs) { tx in
                        HStack {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            Text(tx.title)
                                .font(.subheadline)
                                .foregroundStyle(H2Theme.primaryText)
                            Spacer()
                            Text(tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.subheadline.bold())
                                .foregroundStyle(tx.type == .income ? .green : H2Theme.primaryText)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                Color.clear.frame(height: 80)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    private func transactionsForDay(_ day: Int) -> [AppTransaction] {
        let cal = Calendar.current
        return store.transactions.filter {
            cal.isDate($0.date, equalTo: Date(), toGranularity: .month) &&
            cal.component(.day, from: $0.date) == day
        }
    }
}
