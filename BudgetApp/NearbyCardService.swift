import Foundation
import Combine
import CoreLocation
import UserNotifications
#if canImport(MapKit)
import MapKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// A vault card worth showing because you're close to one of its linked places.
struct NearbyCardSuggestion: Identifiable, Hashable, Sendable {
    var id: String { "\(itemId.uuidString)|\(placeName)" }
    let itemId: UUID
    let cardTitle: String
    let placeName: String
    let distanceMeters: Double
}

/// Finds real places (via MapKit search) for each vault card's linked keywords, e.g. Scene+ → Cineplex,
/// Rec Room, then geofences the closest ones with CLMonitor and suggests the card once you've stayed a few minutes.
@MainActor
final class NearbyCardService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NearbyCardService()

    @Published private(set) var suggestions: [NearbyCardSuggestion] = []
    @Published private(set) var monitoredPlaceCount = 0
    @Published private(set) var statusText = "Off"
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: enabledKey)
            Task { await refresh() }
        }
    }

    /// Called when the user taps a "use this card" notification.
    var onOpenVaultItem: ((UUID) -> Void)?

    private let enabledKey = "h2_nearby_cards_enabled_v1"
    private let monitorName = "H2NearbyCards"
    private let triggerRadius: CLLocationDistance = 100
    /// Driving past or stopping for a moment isn't worth a notification.
    nonisolated static let minimumStay: TimeInterval = 150
    private let arrivalsKey = "h2_nearby_arrivals_v1"
    private let titlesKey = "h2_nearby_titles_v1"
    private let suggestionRadius: CLLocationDistance = 400
    private let locationManager = CLLocationManager()
    #if os(iOS)
    private var monitorTask: Task<CLMonitor, Never>?
    private var eventsTask: Task<Void, Never>?
    #endif
    /// identifier → card title. Kept on disk, because the vault can't be read while the iPhone is locked.
    private var titles: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: titlesKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: titlesKey) }
    }
    /// identifier → when you got there.
    private var arrivals: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: arrivalsKey) as? [String: Date] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: arrivalsKey) }
    }

    private override init() {
        isEnabled = UserDefaults.standard.bool(forKey: "h2_nearby_cards_enabled_v1")
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    /// Enabling asks for "Always" location (needed to notify when the app is closed) and notifications.
    func enable() async {
        _ = await NotificationAndSecurityService.requestNotificationPermission()
        #if os(iOS)
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if locationManager.authorizationStatus == .authorizedWhenInUse {
            locationManager.requestAlwaysAuthorization()
        }
        #endif
        isEnabled = true
    }

    func disable() async {
        isEnabled = false
    }

    /// Picks up arrivals again when iOS starts the app in the background.
    func resume() {
        #if os(iOS)
        guard isEnabled else { return }
        Task { listen(to: await openMonitor()) }
        #endif
    }

    #if os(iOS)
    /// Opening the same monitor twice closes the app, so there's only ever one.
    private func openMonitor() async -> CLMonitor {
        if let monitorTask { return await monitorTask.value }
        let name = monitorName
        let task = Task { await CLMonitor(name) }
        monitorTask = task
        return await task.value
    }
    #endif

    // MARK: - Refresh

    /// Re-searches nearby places for every linked keyword and rebuilds geofences + in-app suggestions.
    func refresh() async {
        #if os(iOS) && canImport(MapKit)
        guard isEnabled else {
            await clearMonitoring()
            suggestions = []
            statusText = "Off"
            return
        }
        // The vault can't be read while the iPhone is locked. What's already being watched carries on.
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        let links = SecureVaultStore.shared.placeLinkIndex()
        guard !links.isEmpty else {
            await clearMonitoring()
            suggestions = []
            statusText = "Link a place to a card (e.g. Scene+ → Cineplex) to get suggestions."
            return
        }
        guard let here = locationManager.location ?? LocationService.shared.currentLocation else {
            statusText = "Waiting for your location…"
            LocationService.shared.requestPermissionIfNeeded()
            return
        }

        var found: [(itemId: UUID, title: String, place: String, coordinate: CLLocationCoordinate2D, distance: Double)] = []
        for link in links {
            for keyword in link.places {
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = keyword
                request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 15_000, longitudinalMeters: 15_000)
                request.resultTypes = .pointOfInterest
                guard let response = try? await MKLocalSearch(request: request).start() else { continue }
                for item in response.mapItems.prefix(3) {
                    let location = item.location
                    // Only keep results whose name actually matches the keyword.
                    let name = item.name ?? keyword
                    guard name.localizedCaseInsensitiveContains(keyword) || keyword.localizedCaseInsensitiveContains(name) else { continue }
                    found.append((link.id, link.title, name, location.coordinate, location.distance(from: here)))
                }
            }
        }

        // iOS allows ~20 monitored conditions per app; keep the closest.
        let closest = found.sorted { $0.distance < $1.distance }.prefix(18)
        suggestions = closest
            .filter { $0.distance <= suggestionRadius }
            .map { NearbyCardSuggestion(itemId: $0.itemId, cardTitle: $0.title, placeName: $0.place, distanceMeters: $0.distance) }

        // Places already being watched are left alone, so opening the app doesn't count as arriving again.
        var wanted: [String: (title: String, coordinate: CLLocationCoordinate2D)] = [:]
        for entry in closest {
            let spot = String(format: "%.4f,%.4f", entry.coordinate.latitude, entry.coordinate.longitude)
            wanted["\(entry.itemId.uuidString)|\(entry.place)|\(spot)"] = (entry.title, entry.coordinate)
        }
        titles = wanted.mapValues(\.title)
        let monitor = await openMonitor()
        let watched = Set(await monitor.identifiers)
        for identifier in watched where wanted[identifier] == nil {
            await monitor.remove(identifier)
            handleDeparture(identifier: identifier)
        }
        for (identifier, place) in wanted where !watched.contains(identifier) {
            let condition = CLMonitor.CircularGeographicCondition(center: place.coordinate, radius: triggerRadius)
            await monitor.add(condition, identifier: identifier, assuming: .unsatisfied)
        }
        monitoredPlaceCount = closest.count
        statusText = closest.isEmpty ? "No linked places within 15 km." : "Watching \(closest.count) nearby place\(closest.count == 1 ? "" : "s")."
        listen(to: monitor)
        #else
        statusText = "Nearby suggestions are available on iPhone."
        #endif
    }

    #if os(iOS)
    private func listen(to monitor: CLMonitor) {
        guard eventsTask == nil else { return }
        eventsTask = Task { [weak self] in
            do {
                for try await event in await monitor.events {
                    switch event.state {
                    case .satisfied: await self?.handleArrival(identifier: event.identifier)
                    case .unsatisfied: self?.handleDeparture(identifier: event.identifier)
                    default: break
                    }
                }
            } catch {
                // Monitoring stopped (e.g. permission revoked); the next refresh rebuilds it.
            }
            self?.eventsTask = nil
        }
    }
    #endif

    private func clearMonitoring() async {
        #if os(iOS)
        let monitor = await openMonitor()
        for identifier in await monitor.identifiers {
            await monitor.remove(identifier)
        }
        #endif
        for identifier in arrivals.keys { handleDeparture(identifier: identifier) }
        monitoredPlaceCount = 0
    }

    /// Whether someone who left at `now` was only passing by, so the reminder shouldn't show.
    nonisolated static func wasPassingBy(arrived: Date, now: Date = Date()) -> Bool {
        now.timeIntervalSince(arrived) < minimumStay
    }

    private func notificationID(_ identifier: String) -> String { "h2_nearby_\(identifier)" }

    /// Leaving early cancels the reminder & lets the next visit count.
    private func handleDeparture(identifier: String) {
        guard let arrived = arrivals[identifier], Self.wasPassingBy(arrived: arrived) else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID(identifier)])
        arrivals[identifier] = nil
    }

    /// Sets the reminder for a few minutes from now. iOS shows it even if BUDget is closed by then.
    private func handleArrival(identifier: String) async {
        let parts = identifier.split(separator: "|").map(String.init)
        guard parts.count >= 2, let itemId = UUID(uuidString: parts[0]) else { return }
        let place = parts[1]
        guard isEnabled else { return }

        // Don't nag: at most one alert per place every 6 hours.
        arrivals = arrivals.filter { Date().timeIntervalSince($0.value) < 6 * 3600 }
        guard arrivals[identifier] == nil else { return }
        arrivals[identifier] = Date()

        let content = UNMutableNotificationContent()
        content.title = "You're at \(place)"
        content.body = titles[identifier].map { "Use your \($0) card. Tap to open it." } ?? "You have a card for this place. Tap to open it."
        content.sound = .default
        content.userInfo = ["vaultItemId": itemId.uuidString]
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Self.minimumStay, repeats: false)
        let request = UNNotificationRequest(identifier: notificationID(identifier), content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    // iOS closes the app if these answer from a background thread, which the async versions can do.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let opensBuddy = info["opensBuddy"] as? Bool == true
        let vaultItem = (info["vaultItemId"] as? String).flatMap(UUID.init(uuidString:))
        nonisolated(unsafe) let finish = completionHandler
        Task { @MainActor in
            if opensBuddy {
                // Waits for Face ID or the PIN, like the Home Screen shortcuts.
                QuickActionCenter.shared.pending = .coach
            } else if let vaultItem {
                self.onOpenVaultItem?(vaultItem)
            }
            finish()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
