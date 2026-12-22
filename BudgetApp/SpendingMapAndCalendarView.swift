import SwiftUI
#if canImport(MapKit)
import MapKit
#endif

// MARK: - Spending Map View (CoreLocation + MapKit)

struct SpendingMapView: View {
    @EnvironmentObject var store: AppDataStore
    @StateObject private var locationService = LocationService.shared

    @State private var selectedTx: AppTransaction?
    #if canImport(MapKit)
    @State private var cameraPosition: MapCameraPosition = .automatic
    #endif

    var body: some View {
        VStack(spacing: 14) {
            // Location Status Bar
            HStack(spacing: 12) {
                Image(systemName: "location.fill")
                    .foregroundStyle(store.activeAccent.highlight)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(store.geotaggedTransactions.count) Geotagged Purchases")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Text(locationService.currentPlaceName.isEmpty ? "Tap Refresh GPS to tag your current neighborhood" : "Current: \(locationService.currentPlaceName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task {
                        _ = await locationService.captureCurrentPlace()
                    }
                } label: {
                    if locationService.isLocating {
                        ProgressView()
                    } else {
                        Label("GPS", systemImage: "location.circle.fill")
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
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(store.activeAccent.primary)
                                        .clipShape(Capsule())

                                    Image(systemName: "mappin.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(store.activeAccent.highlight)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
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
                            .foregroundStyle(.white)
                        Text(selectedTx.locationName ?? "Pinned Location")
                            .font(.caption)
                            .foregroundStyle(store.activeAccent.highlight)
                    }
                    Spacer()
                    Text(selectedTx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
            } else if store.geotaggedTransactions.isEmpty {
                Text("Enable Auto-Tag Location when logging expenses (or tap Quick Apple Pay Charge) to see spending clusters on the map.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Spacer(minLength: 70)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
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
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(store.activeAccent.highlight)
                        Text("\(store.noSpendDaysThisMonth) Days")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("UNPAID BILLS")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(.orange)
                        Text("\(store.upcomingUnpaidBills.count) Left")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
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
                                        Circle().fill(store.activeAccent.highlight).frame(width: 5, height: 5)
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
                                    .stroke(day == store.currentDayOfMonth ? store.activeAccent.highlight : .clear, lineWidth: 1)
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
                        .font(.system(size: 11, weight: .black, design: .rounded))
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
                                .foregroundStyle(.orange)
                            Text("Bill Due: \(bill.name)")
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                            Spacer()
                            Text(bill.netAmount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.subheadline.bold())
                                .foregroundStyle(bill.isPaidThisMonth ? .green : .orange)
                        }
                    }

                    ForEach(dayTxs) { tx in
                        HStack {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 6))
                                .foregroundStyle(store.activeAccent.highlight)
                            Text(tx.title)
                                .font(.subheadline)
                                .foregroundStyle(.white)
                            Spacer()
                            Text(tx.amount.formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                                .font(.subheadline.bold())
                                .foregroundStyle(tx.type == .income ? .green : .white)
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
