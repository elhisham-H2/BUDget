import SwiftUI
#if canImport(MapKit)
import MapKit
#endif

// MARK: - Spending Map View (CoreLocation + MapKit)

struct SpendingMapView: View {
    @EnvironmentObject var store: AppDataStore
    @StateObject private var locationService = LocationService.shared

    @State private var selectedTx: AppTransaction?
    @State private var hasCenteredOnUser = false
    #if canImport(MapKit)
    @State private var cameraPosition: MapCameraPosition = .userLocation(followsHeading: false, fallback: .automatic)
    #endif

    var body: some View {
        VStack(spacing: 14) {
            // Location Status Bar
            HStack(spacing: 12) {
                Image(systemName: locationService.isAuthorized ? "location.fill" : "location.slash.fill")
                    .foregroundStyle(locationService.isAuthorized ? store.activeAccent.inkHighlight : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(store.geotaggedTransactions.count) Geotagged Purchases")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                    Text(locationStatusSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()

                Button {
                    store.shouldOpenAddTransaction = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.subheadline.bold())
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
                .accessibilityLabel("Log purchase at current location")

                Button {
                    Task {
                        await focusOnCurrentLocation(forceRecenter: true)
                    }
                } label: {
                    if locationService.isLocating {
                        ProgressView()
                    } else {
                        Label("Locate", systemImage: "location.circle.fill")
                            .font(.caption.bold())
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

            #if canImport(MapKit)
            Map(position: $cameraPosition) {
                UserAnnotation()

                ForEach(store.geotaggedTransactions) { tx in
                    if let lat = tx.latitude, let lon = tx.longitude {
                        Annotation(
                            tx.title,
                            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)
                        ) {
                            Button {
                                selectedTx = tx
                            } label: {
                                VStack(spacing: 2) {
                                    Text(tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                        .font(.system(size: 12, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(store.activeAccent.primary)
                                        .clipShape(Capsule())

                                    Image(systemName: "mappin.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            #if !os(tvOS) && !os(watchOS)
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
            }
            #endif
            .frame(minHeight: 320, maxHeight: 420)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1)
            )
            #endif

            if let selectedTx {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selectedTx.title)
                            .font(.headline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Text(selectedTx.locationName ?? "Pinned Location")
                            .font(.caption)
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    Spacer()
                    Text(selectedTx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                        .font(.title3.bold())
                        .foregroundStyle(H2Theme.primaryText)
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
            } else if store.geotaggedTransactions.isEmpty {
                Text("Showing your live location. Enable Auto-Tag Location when logging expenses to pin every purchase on the map.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Spacer(minLength: 70)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .task {
            await focusOnCurrentLocation(forceRecenter: false)
        }
        .onChange(of: locationService.currentLocation) { _, newLocation in
            guard let newLocation, !hasCenteredOnUser else { return }
            centerCamera(on: newLocation.coordinate)
        }
        .onDisappear {
            locationService.stopLiveTracking()
        }
    }

    private var locationStatusSubtitle: String {
        if !locationService.currentPlaceName.isEmpty {
            return "You are near: \(locationService.currentPlaceName)"
        }
        if let loc = locationService.currentLocation {
            return String(format: "Live GPS: %.4f, %.4f", loc.coordinate.latitude, loc.coordinate.longitude)
        }
        if locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted {
            return "Location access disabled in System Settings"
        }
        return "Locating your current neighborhood…"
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

    private func centerCamera(on coordinate: CLLocationCoordinate2D) {
        #if canImport(MapKit)
        hasCenteredOnUser = true
        withAnimation(.easeInOut(duration: 0.6)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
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
