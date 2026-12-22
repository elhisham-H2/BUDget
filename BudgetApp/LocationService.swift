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
        }
        #elseif os(macOS)
        if manager.authorizationStatus == .notDetermined {
            manager.requestAlwaysAuthorization()
        }
        #endif
    }

    func captureCurrentPlace() async -> (name: String, latitude: Double, longitude: Double)? {
        requestPermissionIfNeeded()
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
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.currentLocation = latest
            if let cont = self.locationContinuation {
                self.locationContinuation = nil
                cont.resume(returning: latest)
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
