import Foundation
import Combine
import CoreLocation
import UserNotifications
#if canImport(MapKit)
import MapKit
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
/// Rec Room, then geofences the closest ones with CLMonitor and suggests the card when you arrive.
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
    private let triggerRadius: CLLocationDistance = 150
    private let suggestionRadius: CLLocationDistance = 400
    private let locationManager = CLLocationManager()
    #if os(iOS)
    private var monitor: CLMonitor?
    private var eventsTask: Task<Void, Never>?
    #endif
    /// identifier → (item, place) for the currently monitored geofences.
    private var monitoredRegions: [String: (itemId: UUID, title: String, place: String)] = [:]
    private var lastNotified: [String: Date] = [:]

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

        await clearMonitoring()
        let monitor = await CLMonitor(monitorName)
        self.monitor = monitor
        for entry in closest {
            let identifier = "\(entry.itemId.uuidString)|\(entry.place)|\(String(format: "%.4f,%.4f", entry.coordinate.latitude, entry.coordinate.longitude))"
            let condition = CLMonitor.CircularGeographicCondition(center: entry.coordinate, radius: triggerRadius)
            await monitor.add(condition, identifier: identifier, assuming: .unsatisfied)
            monitoredRegions[identifier] = (entry.itemId, entry.title, entry.place)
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
        eventsTask?.cancel()
        eventsTask = Task { [weak self] in
            do {
                for try await event in await monitor.events {
                    guard event.state == .satisfied else { continue }
                    await self?.handleArrival(identifier: event.identifier)
                }
            } catch {
                // Monitoring stopped (e.g. permission revoked); the next refresh rebuilds it.
            }
        }
    }
    #endif

    private func clearMonitoring() async {
        #if os(iOS)
        eventsTask?.cancel()
        if let monitor {
            for identifier in await monitor.identifiers {
                await monitor.remove(identifier)
            }
        }
        #endif
        monitoredRegions = [:]
        monitoredPlaceCount = 0
    }

    private func handleArrival(identifier: String) async {
        let parts = identifier.split(separator: "|").map(String.init)
        guard parts.count >= 2, let itemId = UUID(uuidString: parts[0]) else { return }
        let place = parts[1]
        let title = monitoredRegions[identifier]?.title ?? "your card"

        // Don't nag: at most one alert per place every 6 hours.
        if let last = lastNotified[identifier], Date().timeIntervalSince(last) < 6 * 3600 { return }
        lastNotified[identifier] = Date()

        let content = UNMutableNotificationContent()
        content.title = "You're at \(place)"
        content.body = "Use your \(title) card. Tap to open it in your vault."
        content.sound = .default
        content.userInfo = ["vaultItemId": itemId.uuidString]
        content.interruptionLevel = .timeSensitive
        let request = UNNotificationRequest(identifier: "h2_nearby_\(itemId.uuidString)", content: content, trigger: nil)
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
