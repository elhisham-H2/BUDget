import CoreLocation
import MapKit
import SceneKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Direction finder

enum HolyPlace: String {
    case kaaba, jerusalem
    var spot: CLLocationCoordinate2D { self == .kaaba ? PrayerMath.kaaba : CLLocationCoordinate2D(latitude: 31.7767, longitude: 35.2345) }
    var title: String { self == .kaaba ? "Qibla" : "Toward Jerusalem" }
    var facing: String { self == .kaaba ? "You're facing the qibla" : "You're facing Jerusalem" }
}

/// A real 3D compass: a tilted dial that turns with the phone, & the Kaaba standing on its edge.
@MainActor
private final class CompassScene {
    let scene = SCNScene()
    let camera = SCNNode()
    private let dial = SCNNode(), marker = SCNNode()
    private let ring: SCNMaterial

    init(place: HolyPlace, bearing: Double) {
        func material(_ color: PlatformColor, metal: CGFloat = 0, rough: CGFloat = 0.5) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            (m.diffuse.contents, m.metalness.contents, m.roughness.contents) = (color, metal, rough)
            return m
        }
        let gold = PlatformColor(red: 0.86, green: 0.68, blue: 0.27, alpha: 1)
        ring = material(gold, metal: 0.9, rough: 0.25)
        let plate = SCNNode(geometry: SCNCylinder(radius: 3, height: 0.25))
        plate.geometry?.materials = [material(PlatformColor(white: 0.1, alpha: 1), metal: 0.3)]
        let rim = SCNNode(geometry: SCNTorus(ringRadius: 3, pipeRadius: 0.13))
        rim.geometry?.materials = [ring]
        rim.position.y = 0.12
        dial.addChildNode(plate)
        dial.addChildNode(rim)
        for step in 0..<72 {
            let big = step % 18 == 0, tick = SCNNode(geometry: SCNBox(width: big ? 0.09 : 0.035, height: 0.04, length: big ? 0.45 : 0.2, chamferRadius: 0.01))
            tick.geometry?.materials = [material(step == 0 ? gold : PlatformColor(white: big ? 1 : 0.6, alpha: 1))]
            let angle = Float(step) * 5 * .pi / 180
            tick.position = SCNVector3(x: .init(sin(angle) * 2.6), y: 0.16, z: .init(-cos(angle) * 2.6))
            tick.eulerAngles.y = .init(-angle)
            dial.addChildNode(tick)
        }
        for (index, letter) in ["N", "E", "S", "W"].enumerated() {
            let text = SCNText(string: letter, extrusionDepth: 0.08)
            text.font = PlatformFont.systemFont(ofSize: 0.55, weight: .heavy)
            text.flatness = 0.02
            text.materials = [material(index == 0 ? gold : .white)]
            let node = SCNNode(geometry: text), (low, high) = text.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((low.x + high.x) / 2, (low.y + high.y) / 2, 0)
            let holder = SCNNode(), angle = Float(index) * .pi / 2
            node.eulerAngles.x = .init(-Float.pi / 2)
            holder.position = SCNVector3(x: .init(sin(angle) * 1.95), y: 0.18, z: .init(-cos(angle) * 1.95))
            holder.eulerAngles.y = .init(-angle)
            holder.addChildNode(node)
            dial.addChildNode(holder)
        }
        if place == .kaaba {
            let cube = SCNNode(geometry: SCNBox(width: 0.8, height: 0.85, length: 0.8, chamferRadius: 0.02))
            cube.geometry?.materials = [material(PlatformColor(white: 0.03, alpha: 1), rough: 0.8)]
            let band = SCNNode(geometry: SCNBox(width: 0.82, height: 0.1, length: 0.82, chamferRadius: 0.01))
            band.geometry?.materials = [ring]
            band.position.y = 0.2
            let door = SCNNode(geometry: SCNBox(width: 0.2, height: 0.34, length: 0.02, chamferRadius: 0.01))
            door.geometry?.materials = [ring]
            door.position = SCNVector3(x: 0.14, y: -0.12, z: 0.41)
            cube.addChildNode(band)
            cube.addChildNode(door)
            marker.addChildNode(cube)
        } else {
            let stone = material(PlatformColor(red: 0.93, green: 0.85, blue: 0.7, alpha: 1), rough: 0.9)
            for index in 0..<3 {
                let block = SCNNode(geometry: SCNBox(width: 0.38, height: 0.75, length: 0.38, chamferRadius: 0.04))
                block.geometry?.materials = [stone]
                block.position = SCNVector3(x: .init(Double(index - 1) * 0.42), y: index == 1 ? 0.14 : 0, z: 0)
                marker.addChildNode(block)
            }
        }
        let turn = Float(bearing * .pi / 180), arm = SCNNode()
        marker.position = SCNVector3(x: 0, y: 0.62, z: -2.95)
        let line = SCNNode(geometry: SCNBox(width: 0.12, height: 0.05, length: 2.1, chamferRadius: 0.02))
        line.geometry?.materials = [ring]
        line.position = SCNVector3(x: 0, y: 0.2, z: -1.2)
        arm.addChildNode(marker)
        arm.addChildNode(line)
        arm.eulerAngles.y = .init(-turn)
        dial.addChildNode(arm)
        scene.rootNode.addChildNode(dial)

        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 46
        camera.position = SCNVector3(x: 0, y: 7.4, z: 5.9)
        camera.look(at: SCNVector3(x: 0, y: 0.1, z: -0.15))
        scene.rootNode.addChildNode(camera)
        for (type, power, position) in [(SCNLight.LightType.directional, 900, SCNVector3(x: 3, y: 8, z: 4)), (.ambient, 420, SCNVector3Zero), (.omni, 500, SCNVector3(x: -5, y: 4, z: 5))] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = type
            light.light?.intensity = CGFloat(power)
            light.position = position
            if type == .directional { light.look(at: SCNVector3Zero) }
            scene.rootNode.addChildNode(light)
        }
        scene.background.contents = PlatformColor.clear
    }

    func turn(to heading: Double, isFacing: Bool) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.18
        dial.eulerAngles.y = .init(heading * .pi / 180)
        ring.diffuse.contents = isFacing ? PlatformColor(red: 0.3, green: 0.9, blue: 0.5, alpha: 1) : PlatformColor(red: 0.86, green: 0.68, blue: 0.27, alpha: 1)
        ring.emission.contents = isFacing ? PlatformColor(red: 0.1, green: 0.55, blue: 0.25, alpha: 1) : PlatformColor.black
        SCNTransaction.commit()
    }
}

#if os(macOS)
typealias PlatformColor = NSColor
typealias PlatformFont = NSFont
#else
typealias PlatformColor = UIColor
typealias PlatformFont = UIFont
#endif

struct QiblaFinderView: View {
    enum ViewMode: String, CaseIterable, Identifiable {
        case dial3D = "3d", dial2D = "dial", map = "map"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .dial3D: "3D Kaaba"
            case .dial2D: "Compass"
            case .map: "Map"
            }
        }
    }

    enum MapLook: String, CaseIterable, Identifiable {
        case standard, satellite, hybrid
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var style: MapStyle {
            switch self {
            case .standard: .standard(elevation: .realistic)
            case .satellite: .imagery(elevation: .realistic)
            case .hybrid: .hybrid(elevation: .realistic)
            }
        }
    }

    var place = HolyPlace.kaaba
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @StateObject private var locator = QiblaLocator()
    @ObservedObject private var measurements = MeasurementStore.shared
    @AppStorage("h2_qibla_mode_v1") private var mode: ViewMode = .dial3D
    @AppStorage("h2_qibla_map_style_v1") private var mapLook: MapLook = .standard
    @State private var compass: CompassScene?
    /// Keeps counting past 360, so the dial never spins the long way around.
    @State private var smooth = 0.0
    @State private var wasFacing = false
    @State private var lastNear = 0
    @State private var showingCalibrationHelp = false
    @State private var showingCityPicker = false

    private var isWideLayout: Bool { verticalSizeClass == .compact || horizontalSizeClass == .regular }

    var body: some View {
        ToolPage(title: place.title) {
            if let here = locator.place {
                let bearing = PrayerMath.bearing(latitude: here.latitude, longitude: here.longitude, to: place.spot)
                let off = locator.heading.map { remainder(bearing - $0, 360) }
                let isFacing = off.map { abs($0) <= 3.0 } ?? false
                let needsCalibration = locator.heading != nil && (locator.accuracy < 0 || locator.accuracy > 20)
                let awayKM = PrayerMath.distanceKM(from: here, to: place.spot)
                let sun = PrayerMath.solarPosition(on: Date(), latitude: here.latitude, longitude: here.longitude)
                let moon = PrayerMath.lunarPosition(on: Date(), latitude: here.latitude, longitude: here.longitude)

                VStack(spacing: 14) {
                    locationBanner(here: here)
                        .padding(.horizontal)

                    PillPicker(
                        selection: $mode,
                        options: ViewMode.allCases.map { ($0, store.l($0.title)) }
                    )
                    .padding(.horizontal)

                    if isWideLayout && mode != .map {
                        HStack(alignment: .top, spacing: 16) {
                            compassPrimaryColumn(
                                here: here,
                                bearing: bearing,
                                off: off,
                                isFacing: isFacing,
                                needsCalibration: needsCalibration,
                                sun: sun,
                                moon: moon,
                                dialHeight: verticalSizeClass == .compact ? 250 : 340
                            )
                            .frame(maxWidth: .infinity)

                            VStack(spacing: 14) {
                                alignmentSummaryCard(bearing: bearing, off: off, isFacing: isFacing, awayKM: awayKM, sun: sun, moon: moon)
                                mapCard(here: here, bearing: bearing, awayKM: awayKM)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal)
                    } else {
                        if mode == .map {
                            alignmentSummaryCard(bearing: bearing, off: off, isFacing: isFacing, awayKM: awayKM, sun: sun, moon: moon)
                                .padding(.horizontal)
                            mapCard(here: here, bearing: bearing, awayKM: awayKM, tall: true)
                                .padding(.horizontal)
                        } else {
                            compassPrimaryColumn(
                                here: here,
                                bearing: bearing,
                                off: off,
                                isFacing: isFacing,
                                needsCalibration: needsCalibration,
                                sun: sun,
                                moon: moon,
                                dialHeight: 330
                            )
                            .padding(.horizontal)

                            alignmentSummaryCard(bearing: bearing, off: off, isFacing: isFacing, awayKM: awayKM, sun: sun, moon: moon)
                                .padding(.horizontal)

                            mapCard(here: here, bearing: bearing, awayKM: awayKM)
                                .padding(.horizontal)
                        }
                    }

                    if place == .kaaba { PrayerTimesCard() }
                }
                .onAppear {
                    if compass == nil { compass = CompassScene(place: place, bearing: bearing) }
                }
                .onChange(of: "\(here.latitude),\(here.longitude)") { _, _ in
                    compass = CompassScene(place: place, bearing: bearing)
                }
                .onChange(of: locator.heading) { _, heading in follow(heading, bearing) }
            } else {
                HalalCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(store.l(locator.isBlocked
                                     ? "Allow location for BUDget in iPhone Settings to find the way."
                                     : "Finding where you are…"))
                            .font(.subheadline)
                        HStack(spacing: 10) {
                            Button {
                                locator.refreshLocation()
                                H2Haptic.tap()
                            } label: {
                                Label(store.l("Retry GPS"), systemImage: "location.fill")
                                    .font(.caption.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)

                            Button {
                                showingCityPicker = true
                                H2Haptic.tap()
                            } label: {
                                Label(store.l("Pick a city"), systemImage: "mappin.and.ellipse")
                                    .font(.caption.bold())
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
        .onAppear { locator.start(heading: true) }
        .onDisappear { locator.stop() }
        .alert(store.l("Compass Calibration Guide"), isPresented: $showingCalibrationHelp) {
            Button(store.l("OK"), role: .cancel) {}
        } message: {
            Text(store.l("1. Hold your iPhone flat in front of you.\n2. Move it slowly in a smooth figure-8 motion 3 times.\n3. Step away from MagSafe wallets, speakers, or car metal.\n4. When the ring locks green within ±3°, you are aligned."))
        }
        .sheet(isPresented: $showingCityPicker) {
            cityFallbackSheet.h2Sheet(store)
        }
    }

    private func locationBanner(here: CLLocationCoordinate2D) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "location.circle.fill")
                .font(.title3)
                .foregroundStyle(store.activeAccent.inkHighlight)
            VStack(alignment: .leading, spacing: 1) {
                Text(locator.placeName ?? store.l("Current area"))
                    .font(.subheadline.weight(.heavy))
                    .lineLimit(1)
                Text(String(format: "%.2f°, %.2f°", here.latitude, here.longitude))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                locator.refreshLocation()
                H2Haptic.tap()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.bold())
                    .padding(8)
                    .background(H2Theme.obsidianElevated, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.l("Refresh location"))

            Button {
                showingCityPicker = true
                H2Haptic.tap()
            } label: {
                Label(store.l("City"), systemImage: "globe")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(H2Theme.obsidianElevated, in: .capsule)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 16, style: .continuous))
    }

    private func compassPrimaryColumn(
        here: CLLocationCoordinate2D,
        bearing: Double,
        off: Double?,
        isFacing: Bool,
        needsCalibration: Bool,
        sun: (azimuth: Double, altitude: Double),
        moon: (azimuth: Double, altitude: Double),
        dialHeight: CGFloat
    ) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Label("\(store.l("Target")) \(Int(bearing.rounded()))° \(PrayerMath.compassDirection(bearing))", systemImage: "safari.fill")
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                if let heading = locator.heading {
                    Label(
                        isFacing ? store.l("Locked ±3°") : "\(store.l("Heading")) \(Int(heading.rounded()))°",
                        systemImage: isFacing ? "lock.fill" : "location.north.fill"
                    )
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(isFacing ? Color.green.opacity(0.22) : H2Theme.obsidianElevated, in: .capsule)
                    .foregroundStyle(isFacing ? .green : H2Theme.primaryText)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))

            if mode == .dial3D {
                ZStack {
                    if let compass {
                        ClearScene(scene: compass.scene, camera: compass.camera)
                            .frame(height: dialHeight)
                            .allowsHitTesting(false)
                    }
                    let ringSize = min(dialHeight - 36, 286)
                    Circle()
                        .stroke(isFacing ? Color.green : store.activeAccent.primary.opacity(0.3), lineWidth: isFacing ? 5 : 2)
                        .frame(width: ringSize, height: ringSize)
                        .scaleEffect(isFacing && !reducesMotion ? 1.04 : 1.0)
                        .shadow(color: isFacing ? .green.opacity(0.5) : .clear, radius: 14)
                        .allowsHitTesting(false)
                    VStack {
                        Image(systemName: "triangle.fill")
                            .rotationEffect(.degrees(180))
                            .font(.title3.bold())
                            .foregroundStyle(isFacing ? .green : H2Theme.primaryText)
                        Spacer()
                    }
                    .frame(height: dialHeight - 8)
                    .allowsHitTesting(false)
                }
                .accessibilityHidden(true)
            } else {
                QiblaInstrumentDial(
                    bearing: bearing,
                    heading: locator.heading,
                    isFacing: isFacing,
                    accent: store.activeAccent,
                    sun: sun,
                    moon: moon,
                    reducesMotion: reducesMotion
                )
                .frame(width: dialHeight - 16, height: dialHeight - 16)
                .frame(maxWidth: .infinity)
            }

            Text(off == nil ? "\(Int(bearing.rounded()))°" : isFacing ? store.l(place.facing) : "\(Int(abs(off ?? 0).rounded()))°")
                .font(.system(size: isFacing ? 30 : 54, weight: .heavy, design: .rounded))
                .tracking(-1.5)
                .contentTransition(.numericText())
                .foregroundStyle(isFacing ? .green : H2Theme.primaryText)
                .multilineTextAlignment(.center)

            if let off, !isFacing {
                Label(store.l(off > 0 ? "Turn right" : "Turn left"), systemImage: off > 0 ? "arrow.turn.up.right" : "arrow.turn.up.left")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }

            Button { showingCalibrationHelp = true } label: {
                if needsCalibration {
                    Label(store.l("Figure-8 calibration suggested · Tap for help"), systemImage: "infinity")
                        .font(.caption.bold())
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.orange.opacity(0.18), in: .capsule)
                        .foregroundStyle(.orange)
                } else {
                    Label(store.l("Compass calibration guide"), systemImage: "questionmark.circle")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }
            .buttonStyle(.plain)

            Text(store.l(locator.heading == nil ? "From north. This device has no compass." : needsCalibration ? "The compass isn't sure. Move your phone in a figure 8, away from metal and magnets." : "Hold your phone flat, away from metal and magnets."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func alignmentSummaryCard(
        bearing: Double,
        off: Double?,
        isFacing: Bool,
        awayKM: Double,
        sun: (azimuth: Double, altitude: Double),
        moon: (azimuth: Double, altitude: Double)
    ) -> some View {
        HalalCard {
            HStack {
                HealthNumber("Direction", "\(Int(bearing.rounded()))° \(PrayerMath.compassDirection(bearing))")
                HealthNumber("Distance", measurements.prefs.formatDistance(awayKM))
            }
            if sun.altitude > -1 || moon.altitude > -1 {
                Divider()
                Text(store.l("Celestial sightlines (zero magnetic interference)")).font(.caption.bold()).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    if sun.altitude > -1 {
                        let sunDiff = Int(remainder(bearing - sun.azimuth, 360).rounded())
                        VStack(alignment: .leading, spacing: 2) {
                            Label("\(store.l("Sun")) · \(Int(sun.azimuth.rounded()))°", systemImage: "sun.max.fill")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(.orange)
                            Text("\(store.l(place.title)): \(abs(sunDiff))° \(store.l(sunDiff >= 0 ? "right of sun" : "left of sun"))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if moon.altitude > -1 {
                        let moonDiff = Int(remainder(bearing - moon.azimuth, 360).rounded())
                        VStack(alignment: .leading, spacing: 2) {
                            Label("\(store.l("Moon")) · \(Int(moon.azimuth.rounded()))°", systemImage: "moon.stars.fill")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(.cyan)
                            Text("\(store.l(place.title)): \(abs(moonDiff))° \(store.l(moonDiff >= 0 ? "right of moon" : "left of moon"))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func mapCard(here: CLLocationCoordinate2D, bearing: Double, awayKM: Double, tall: Bool = false) -> some View {
        HalalCard {
            HStack {
                Text(store.l("Geodesic path")).h2Heading()
                Spacer()
                Picker("", selection: $mapLook) {
                    ForEach(MapLook.allCases) { item in
                        Text(store.l(item.title)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 210)
            }
            Map(initialPosition: .automatic, interactionModes: [.zoom, .pan]) {
                MapPolyline(MKGeodesicPolyline(coordinates: [here, place.spot], count: 2)).stroke(.green, lineWidth: 4)
                Marker(store.l("You"), systemImage: "location.fill", coordinate: here).tint(.blue)
                Marker(place == .kaaba ? store.l("Kaaba") : store.l("Jerusalem"), systemImage: "star.fill", coordinate: place.spot).tint(.green)
            }
            .mapStyle(mapLook.style)
            .contentMargins(30, for: .automatic)
            .frame(height: tall ? 330 : 210)
            .clipShape(.rect(cornerRadius: 22))
            Text(store.l("Line your street up with the green line if the compass is being difficult."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var cityFallbackSheet: some View {
        ToolPage(title: "Choose city") {
            let saved = WeatherCenter.shared.savedPlaces
            if !saved.isEmpty {
                HalalCard {
                    Text(store.l("Saved places")).h2Heading()
                    ForEach(saved) { city in
                        cityRow(name: city.displayName, subtitle: city.subtitle, coordinate: city.coordinate)
                    }
                }
            }
            HalalCard {
                Text(store.l("World cities")).h2Heading()
                ForEach(SavedWeatherPlace.presets) { city in
                    cityRow(name: city.name, subtitle: city.subtitle, coordinate: city.coordinate)
                }
            }
        }
    }

    private func cityRow(name: String, subtitle: String, coordinate: CLLocationCoordinate2D) -> some View {
        Button {
            locator.setManualPlace(coordinate, name: subtitle.isEmpty ? name : "\(name), \(subtitle)")
            H2Haptic.success()
            showingCityPicker = false
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.subheadline.weight(.bold))
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                let b = PrayerMath.bearing(latitude: coordinate.latitude, longitude: coordinate.longitude, to: place.spot)
                Text("\(Int(b.rounded()))° \(PrayerMath.compassDirection(b))")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    static let points = PrayerMath.compassPoints

    /// Light taps as you get close, then one clear buzz when you're there (±3° lock).
    private func follow(_ heading: Double?, _ bearing: Double) {
        guard let heading else { return }
        smooth += remainder(heading - smooth, 360)
        let off = abs(remainder(bearing - heading, 360)), isFacing = off <= 3.0
        compass?.turn(to: smooth, isFacing: isFacing)
        if isFacing, !wasFacing { H2Haptic.success() }
        let near = off < 24 ? Int(off / 6) : 9
        if !isFacing, near != lastNear, near < 4 { H2Haptic.tap(1 - Double(near) * 0.22) }
        (wasFacing, lastNear) = (isFacing, near)
    }
}

private struct QiblaInstrumentDial: View {
    let bearing: Double
    let heading: Double?
    let isFacing: Bool
    let accent: H2ThemeAccent
    let sun: (azimuth: Double, altitude: Double)
    let moon: (azimuth: Double, altitude: Double)
    let reducesMotion: Bool

    var body: some View {
        let dialRotation = -(heading ?? 0)
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size * 0.45

            ZStack {
                Circle()
                    .fill(H2Theme.obsidianSurface)
                    .overlay(Circle().stroke(isFacing ? Color.green : accent.primary.opacity(0.38), lineWidth: isFacing ? 4 : 2))
                    .shadow(color: isFacing ? .green.opacity(0.45) : .clear, radius: 14)

                VStack {
                    Image(systemName: "triangle.fill")
                        .rotationEffect(.degrees(180))
                        .font(.subheadline.bold())
                        .foregroundStyle(isFacing ? .green : .white)
                        .offset(y: -10)
                    Spacer()
                }

                ZStack {
                    Canvas { context, canvasSize in
                        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                        let r = min(canvasSize.width, canvasSize.height) * 0.44
                        for deg in stride(from: 0, to: 360, by: 5) {
                            let isMajor = deg % 30 == 0
                            let angle = Angle.degrees(Double(deg) - 90).radians
                            let inner = r - (isMajor ? 14 : 7)
                            let p1 = CGPoint(x: center.x + CGFloat(cos(angle)) * inner, y: center.y + CGFloat(sin(angle)) * inner)
                            let p2 = CGPoint(x: center.x + CGFloat(cos(angle)) * r, y: center.y + CGFloat(sin(angle)) * r)
                            var path = Path()
                            path.move(to: p1)
                            path.addLine(to: p2)
                            context.stroke(
                                path,
                                with: .color(deg == 0 ? .red : (isMajor ? .white.opacity(0.75) : .white.opacity(0.28))),
                                lineWidth: isMajor ? 2 : 1
                            )
                        }

                        let qiblaAngle = Angle.degrees(bearing - 90).radians
                        var ray = Path()
                        ray.move(to: center)
                        ray.addLine(to: CGPoint(x: center.x + CGFloat(cos(qiblaAngle)) * (r - 12), y: center.y + CGFloat(sin(qiblaAngle)) * (r - 12)))
                        context.stroke(ray, with: .color(isFacing ? .green : accent.primary), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    }

                    ForEach([(0.0, "N", Color.red), (90.0, "E", .secondary), (180.0, "S", .secondary), (270.0, "W", .secondary)], id: \.1) { deg, title, color in
                        let angle = Angle.degrees(deg - 90).radians
                        Text(title)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(color)
                            .position(
                                x: geo.size.width / 2 + CGFloat(cos(angle)) * (radius - 30),
                                y: geo.size.height / 2 + CGFloat(sin(angle)) * (radius - 30)
                            )
                    }

                    if sun.altitude > -1 {
                        let a = Angle.degrees(sun.azimuth - 90).radians
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.orange)
                            .position(
                                x: geo.size.width / 2 + CGFloat(cos(a)) * (radius - 14),
                                y: geo.size.height / 2 + CGFloat(sin(a)) * (radius - 14)
                            )
                    }

                    if moon.altitude > -1 {
                        let a = Angle.degrees(moon.azimuth - 90).radians
                        Image(systemName: "moon.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.cyan)
                            .position(
                                x: geo.size.width / 2 + CGFloat(cos(a)) * (radius - 14),
                                y: geo.size.height / 2 + CGFloat(sin(a)) * (radius - 14)
                            )
                    }

                    let qAngle = Angle.degrees(bearing - 90).radians
                    KaabaIcon(size: 24)
                        .shadow(color: isFacing ? .green : accent.primary, radius: 8)
                        .position(
                            x: geo.size.width / 2 + CGFloat(cos(qAngle)) * (radius - 8),
                            y: geo.size.height / 2 + CGFloat(sin(qAngle)) * (radius - 8)
                        )
                }
                .rotationEffect(.degrees(dialRotation))
                .animation(reducesMotion ? nil : .easeOut(duration: 0.18), value: dialRotation)

                Circle()
                    .fill(isFacing ? Color.green : accent.primary)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(.black, lineWidth: 2))
            }
        }
        .accessibilityHidden(true)
    }
}

struct PrayerTimesCard: View {
    @EnvironmentObject private var store: AppDataStore

    var body: some View {
        if let times = PrayerReminders.times(on: Date()), let place = PrayerReminders.place {
            let next = PrayerReminders.upcoming().first
            HalalCard {
                HStack { Text(store.l("Today")).h2Heading(); Spacer(); Text(Self.hijri).font(.subheadline.bold()).foregroundStyle(.secondary) }
                if let next { Text("\(store.l(next.prayer.title)) \(next.date.formatted(.relative(presentation: .named).locale(store.activeAppLocale)))").font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(H2Theme.notice) }
                ForEach(Prayer.allCases) { prayer in
                    line(PrayerReminders.displayName(for: prayer), times[prayer], isNext: next?.prayer == prayer && next.map { Calendar.current.isDateInToday($0.date) } ?? false)
                    if prayer == .fajr { line(PrayerReminders.customNames()["sunrise"] ?? "Sunrise", PrayerMath.daylight(on: Date(), latitude: place.latitude, longitude: place.longitude)?.rise, isExtra: true) }
                }
                if let maghrib = times[.maghrib], let fajr = Calendar.current.date(byAdding: .day, value: 1, to: Date()).flatMap({ PrayerReminders.times(on: $0)?[.fajr] }) {
                    line("Last third of the night", fajr.addingTimeInterval(-fajr.timeIntervalSince(maghrib) / 3), isExtra: true)
                }
                Text(store.l("Times are calculated and can differ from your mosque by a few minutes. You can match them in Prayer settings.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    static var hijri: String {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = .current
        let day = calendar.date(byAdding: .day, value: UserDefaults.standard.integer(forKey: "h2_hijri_shift_v1"), to: Date()) ?? Date()
        return day.formatted(Date.FormatStyle(date: .long, time: .omitted, calendar: calendar))
    }

    private func line(_ title: String, _ date: Date?, isNext: Bool = false, isExtra: Bool = false) -> some View {
        HStack { Text(store.l(title)); Spacer(); Text(date?.formatted(date: .omitted, time: .shortened) ?? "") }
            .font(.system(isExtra ? .subheadline : .headline, design: .rounded, weight: isExtra ? .medium : .heavy))
            .foregroundStyle(isNext ? H2Theme.notice : isExtra ? .secondary : H2Theme.primaryText)
    }
}

// MARK: - Settings

struct PrayerSettingsView: View {
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var locator = QiblaLocator()
    @ObservedObject private var athan = Athan.shared
    @AppStorage(PrayerReminders.enabledKey) private var isOn = false
    @AppStorage(PrayerReminders.qiblaKey) private var showsQibla = false
    @AppStorage(PrayerReminders.methodKey) private var method = PrayerMethod.northAmerica
    @AppStorage(PrayerReminders.hanafiKey) private var isHanafi = false
    @AppStorage(PrayerReminders.highLatitudeKey) private var highLatitudeRule = HighLatitudeRule.angleBased
    @AppStorage(PrayerReminders.mutedKey) private var muted = ""
    @AppStorage(PrayerReminders.adjustKey) private var adjust = ""
    @AppStorage(PrayerReminders.beforeKey) private var before = 0
    @AppStorage(PrayerMethod.fajrAngleKey) private var fajrAngle = 15.0
    @AppStorage(PrayerMethod.ishaAngleKey) private var ishaAngle = 15.0
    @AppStorage(PrayerAlarms.key) private var alarms = ""
    @AppStorage(PrayerAlarms.fajrAgainKey) private var fajrAgain = false
    @AppStorage(PrayerAlarms.fajrEarlyKey) private var fajrEarly = 0
    @AppStorage("h2_hijri_shift_v1") private var hijriShift = 0
    @AppStorage("h2_sunrise_notify_v1") private var sunriseNotify = false
    @AppStorage(PrayerReminders.customNamesKey) private var customNamesData = Data()
    @State private var isBlocked = false
    @State private var alarmsBlocked = false
    @State private var isPickingAudio = false
    @State private var audioError: String?
    @State private var activeFeaturedSheet: FeaturedSheet?
    @State private var showingColors = false
    @State private var showingCustomNames = false
    @State private var showingLanguages = false
    @State private var selectedAccentDraft: H2ThemeAccent = .royalPurple

    private enum FeaturedSheet: String, Identifiable {
        case widgets, alarms, siri, calendar
        var id: String { rawValue }
    }

    var body: some View {
        let recommendedHighLat: HighLatitudeRule = abs(locator.place?.latitude ?? 45) >= 48 ? .middleOfNight : .angleBased

        Form {
            // Featured 2x2 Gradient Tiles (matching Athan Settings)
            Section {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    featuredTile("Widgets", colors: [Color(red: 0.14, green: 0.56, blue: 0.62), Color(red: 0.25, green: 0.62, blue: 0.86)]) {
                        activeFeaturedSheet = .widgets
                    }
                    featuredTile("Prayer Alarms", colors: [Color(red: 0.22, green: 0.28, blue: 0.72), Color(red: 0.36, green: 0.32, blue: 0.92)]) {
                        activeFeaturedSheet = .alarms
                    }
                    featuredTile("Siri", colors: [Color(red: 0.28, green: 0.22, blue: 0.78), Color(red: 0.45, green: 0.30, blue: 0.85)]) {
                        activeFeaturedSheet = .siri
                    }
                    featuredTile("Calendar", colors: [Color(red: 0.62, green: 0.38, blue: 0.32), Color(red: 0.78, green: 0.54, blue: 0.34)]) {
                        activeFeaturedSheet = .calendar
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            } header: {
                Text(store.l("Featured"))
            }

            // Appearance: Colors, Custom Names, Language
            Section {
                Button {
                    selectedAccentDraft = store.activeAccent
                    showingColors = true
                } label: {
                    HStack {
                        Text(store.l("Colors"))
                            .foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Circle()
                            .fill(store.activeAccent.primary)
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1.5))
                        Image(systemName: "chevron.forward")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Button { showingCustomNames = true } label: {
                    HStack {
                        Text(store.l("Custom Names"))
                            .foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        let customCount = PrayerReminders.customNames(customNamesData).count
                        if customCount > 0 {
                            Text("\(customCount)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "chevron.forward")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Button { showingLanguages = true } label: {
                    HStack {
                        Text(store.l("Change Language"))
                            .foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Text(store.appLanguage.nativeDisplayName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Image(systemName: "globe")
                            .font(.subheadline.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
                .buttonStyle(.plain)
            } header: {
                Text(store.l("Appearance"))
            }
            .listRowBackground(H2Theme.obsidianSurface)

            // Calculation Method
            Section {
                Picker(store.l("Method"), selection: $method) {
                    ForEach(PrayerMethod.allCases) { Text(store.l($0.title)).tag($0) }
                }
                if method == .custom {
                    Stepper("\(store.l("Fajr")): \(fajrAngle.formatted())°", value: $fajrAngle, in: 10...20, step: 0.5)
                    Stepper("\(store.l("Isha")): \(ishaAngle.formatted())°", value: $ishaAngle, in: 10...20, step: 0.5)
                }
                Stepper("\(store.l("Hijri date")): \(hijriShift > 0 ? "+" : "")\(hijriShift)", value: $hijriShift, in: -2...2)
            } header: {
                Text(store.l("Calculation Method"))
            } footer: {
                Text(store.l("Calculation methods primarily differ in Fajr and Isha sun angles."))
            }
            .listRowBackground(H2Theme.obsidianSurface)

            // Madhab Asr Adjustment
            Section {
                Picker(store.l("Madhab Asr Adjustment"), selection: $isHanafi) {
                    Text(store.l("Default")).tag(false)
                    Text(store.l("Hanafi")).tag(true)
                }
                .pickerStyle(.segmented)
            } header: {
                Text(store.l("Madhab Asr Adjustment"))
            } footer: {
                Text(store.l("The Hanafi madhab uses later Asr times, taking place when the length of a shadow increases in length by double the length of an object since solar noon."))
            }
            .listRowBackground(H2Theme.obsidianSurface)

            // High Latitude Rule
            Section {
                Picker(store.l("High Latitude Rule"), selection: $highLatitudeRule) {
                    ForEach(HighLatitudeRule.allCases) { rule in
                        Text(store.l(rule.title)).tag(rule)
                    }
                }
            } header: {
                Text(store.l("High Latitude Rule"))
            } footer: {
                Text("\(store.l("Countries north of a certain latitude often apply a High Latitude Rule. The recommended rule for your region is")) \"\(store.l(recommendedHighLat.title))\".")
            }
            .listRowBackground(H2Theme.obsidianSurface)

            // Athan Sound + Fajr Athan
            Section {
                Picker(store.l("Athan Sound"), selection: $athan.mainPreset) {
                    ForEach(AthanPreset.allCases) { preset in
                        Text(store.l(preset == .customFile && Athan.isReady ? athan.name : preset.title)).tag(preset)
                    }
                }
                Picker(store.l("Fajr Athan"), selection: $athan.fajrPreset) {
                    ForEach(AthanPreset.allCases) { preset in
                        Text(store.l(preset == .customFile && Athan.isReady ? athan.name : preset.title)).tag(preset)
                    }
                }
                HStack(spacing: 10) {
                    Button { isPickingAudio = true } label: {
                        Label(store.l(Athan.isReady ? "Change Custom File" : "Import Athan Audio"), systemImage: "folder.fill")
                    }
                    Spacer()
                    Button {
                        if athan.isPlaying { athan.stop() } else { athan.preview(athan.mainPreset) }
                    } label: {
                        Label(store.l(athan.isPlaying ? "Stop" : "Preview"), systemImage: athan.isPlaying ? "stop.fill" : "play.fill")
                    }
                    .buttonStyle(.bordered)
                }
                if let audioError {
                    Text(store.l(audioError)).font(.caption).foregroundStyle(H2Theme.notice)
                }
            } header: {
                Text(store.l("Athan Sound"))
            } footer: {
                Text(store.l("Full Athan can play when your iPhone is locked or BUDget is open."))
            }
            .listRowBackground(H2Theme.obsidianSurface)

            // Notifications (with per-prayer bell + audio/alarm status circles + Sunrise!)
            Section {
                Toggle(store.l("Prayer reminders"), isOn: $isOn)
                Toggle(store.l("Qibla finder on Home"), isOn: $showsQibla)

                ForEach(Prayer.allCases) { prayer in
                    NavigationLink {
                        PrayerControlView(prayer: prayer).environmentObject(store)
                    } label: {
                        notificationRow(
                            title: PrayerReminders.displayName(for: prayer),
                            icon: prayerIcon(prayer),
                            bellOn: isOn && !Set(muted.split(separator: ",").map(String.init)).contains(prayer.rawValue),
                            soundOn: PrayerSound.of(prayer) != .off && PrayerSound.of(prayer) != .silent,
                            alarmOn: PrayerAlarms.isAvailable && PrayerAlarms.chosen.contains(prayer.rawValue)
                        )
                    }
                    if prayer == .fajr {
                        Button { sunriseNotify.toggle(); H2Haptic.tap() } label: {
                            notificationRow(
                                title: PrayerReminders.customNames(customNamesData)["sunrise"] ?? "Sunrise",
                                icon: "sunrise.fill",
                                bellOn: sunriseNotify,
                                soundOn: sunriseNotify,
                                alarmOn: false
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if isOn {
                    Picker(store.l("Also remind me"), selection: $before) {
                        Text(store.l("Only at the time")).tag(0)
                        ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0) \(store.l("minutes before"))").tag($0) }
                    }
                }
            } header: {
                Text(store.l("Notifications"))
            } footer: {
                Text(store.l(PrayerReminders.messages[0]))
            }
            .listRowBackground(H2Theme.obsidianSurface)

            if isBlocked || locator.isBlocked {
                Text(store.l(locator.isBlocked ? "Allow location for BUDget in iPhone Settings to work out prayer times." : "Notifications are off for BUDget in iPhone Settings."))
                    .font(.caption).foregroundStyle(H2Theme.notice).listRowBackground(H2Theme.obsidianSurface)
            }

            if PrayerAlarms.isAvailable {
                Section {
                    ForEach(Prayer.allCases) { prayer in Toggle(store.l(PrayerReminders.displayName(for: prayer)), isOn: list($alarms, prayer, inverted: false)) }
                    if alarms.contains("fajr") {
                        Picker(store.l("Ring for Fajr"), selection: $fajrEarly) {
                            Text(store.l("At the time")).tag(0)
                            ForEach([10, 15, 30, 45, 60], id: \.self) { Text("\($0) \(store.l("minutes before"))").tag($0) }
                        }
                        Toggle(store.l("Ring again 10 minutes later"), isOn: $fajrAgain)
                    }
                    if alarmsBlocked { Text(store.l("Allow alarms for BUDget in iPhone Settings.")).font(.caption).foregroundStyle(H2Theme.notice) }
                } header: { Text(store.l("Alarms")) } footer: {
                    Text(store.l("Real alarms that ring in silent mode and Focus. They follow the prayer times each day by themselves."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }

            Section {
                ForEach(Prayer.allCases) { prayer in
                    let minutes = PrayerReminders.adjustments(adjust)[prayer] ?? 0
                    Stepper("\(store.l(PrayerReminders.displayName(for: prayer))): \(minutes > 0 ? "+" : "")\(minutes) \(store.l("min"))", value: Binding(get: { minutes }, set: { new in
                        var all = PrayerReminders.adjustments(adjust)
                        all[prayer] = new == 0 ? nil : new
                        adjust = all.map { "\($0.key.rawValue):\($0.value)" }.sorted().joined(separator: ",")
                    }), in: -60...60)
                }
            } header: { Text(store.l("Match my mosque")) } footer: {
                Text(store.l("Times are calculated on your iPhone and can differ from your mosque by a few minutes. Open BUDget every few days to keep reminders and alarms coming, and when you travel."))
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
        .tint(store.activeAccent.primary)
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("Prayer & Qibla"))
        .h2InlineNavigationTitle()
        .fileImporter(isPresented: $isPickingAudio, allowedContentTypes: [.audio]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let ok = await athan.use(url)
                if ok { athan.mainPreset = .customFile }
                audioError = ok ? nil : "That file couldn't be used. Try an MP3 or M4A."
                await PrayerReminders.refresh(language: store.appLanguage)
            }
        }
        .sheet(item: $activeFeaturedSheet) { sheet in
            Group {
                switch sheet {
                case .widgets: PrayerWidgetsGuideSheet()
                case .alarms: PrayerAlarmsSheet()
                case .siri: PrayerSiriGuideSheet()
                case .calendar: SunnahFastingView()
                }
            }
            .h2Sheet(store)
        }
        .sheet(isPresented: $showingColors) {
            NavigationStack {
                Form {
                    LookSection(accent: $selectedAccentDraft)
                        .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
                .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
                .navigationTitle(store.l("Colors"))
                .h2InlineNavigationTitle()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { showingColors = false } } }
            }
            .onChange(of: selectedAccentDraft) { _, newAccent in
                store.updateActiveProfileSettings(themeAccent: newAccent)
            }
            .h2Sheet(store)
        }
        .sheet(isPresented: $showingCustomNames) {
            CustomPrayerNamesSheet().h2Sheet(store)
        }
        .sheet(isPresented: $showingLanguages) {
            NavigationStack {
                List(AppLanguage.allCases) { lang in
                    Button {
                        store.appLanguage = lang
                        showingLanguages = false
                    } label: {
                        HStack {
                            Text("\(lang.flagEmoji) \(lang.nativeDisplayName)")
                            Spacer()
                            if store.appLanguage == lang {
                                Image(systemName: "checkmark").foregroundStyle(store.activeAccent.primary)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
                .h2HideScrollBackground()
                .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
                .navigationTitle(store.l("Change Language"))
                .h2InlineNavigationTitle()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { showingLanguages = false } } }
            }
            .h2Sheet(store)
        }
        .onChange(of: isOn) { _, isOn in
            if isOn { locator.start(heading: false) }
            Task {
                if isOn { isBlocked = !(await NotificationAndSecurityService.requestNotificationPermission()) }
                await PrayerReminders.refresh(language: store.appLanguage)
            }
        }
        .onChange(of: showsQibla) { _, isOn in if isOn { locator.start(heading: false) } }
        .onChange(of: alarms) { old, new in
            locator.start(heading: false)
            Task {
                if new.count > old.count { alarmsBlocked = !(await PrayerAlarms.ask()) }
                await PrayerReminders.refresh(language: store.appLanguage)
            }
        }
        .onChange(of: "\(method.rawValue)\(isHanafi)\(highLatitudeRule.rawValue)\(muted)\(adjust)\(before)\(fajrAngle)\(ishaAngle)\(fajrAgain)\(fajrEarly)\(hijriShift)\(customNamesData.count)\(locator.place?.latitude ?? 0)") {
            Task { await PrayerReminders.refresh(language: store.appLanguage) }
        }
    }

    private func featuredTile(_ title: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button {
            H2Haptic.tap()
            action()
        } label: {
            HStack {
                Text(store.l(title))
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(colors.first ?? .black)
                    .frame(width: 24, height: 24)
                    .background(.white, in: .circle)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.h2Press)
    }

    private func notificationRow(title: String, icon: String, bellOn: Bool, soundOn: Bool, alarmOn: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(store.l(title))
                .font(.system(.body, design: .rounded, weight: .semibold))
                .foregroundStyle(H2Theme.primaryText)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: bellOn ? "bell.fill" : "bell.slash.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(bellOn ? .black : .white)
                    .frame(width: 24, height: 24)
                    .background(bellOn ? Color.white : Color.white.opacity(0.22), in: .circle)
                Image(systemName: alarmOn ? "alarm.fill" : soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle((alarmOn || soundOn) ? .black : .white)
                    .frame(width: 24, height: 24)
                    .background((alarmOn || soundOn) ? Color.white : Color.white.opacity(0.22), in: .circle)
            }
        }
        .contentShape(.rect)
    }

    private func prayerIcon(_ prayer: Prayer) -> String {
        switch prayer {
        case .fajr: "sun.horizon.fill"
        case .dhuhr: "sun.max.fill"
        case .asr: "sun.min.fill"
        case .maghrib: "sunset.fill"
        case .isha: "moon.stars.fill"
        }
    }

    private func list(_ text: Binding<String>, _ prayer: Prayer, inverted: Bool) -> Binding<Bool> {
        let names = Set(text.wrappedValue.split(separator: ",").map(String.init))
        return Binding(get: { names.contains(prayer.rawValue) != inverted }, set: { text.wrappedValue = ($0 != inverted ? names.union([prayer.rawValue]) : names.subtracting([prayer.rawValue])).sorted().joined(separator: ",") })
    }
}

private struct CustomPrayerNamesSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State private var names: [String: String] = PrayerReminders.customNames()

    private let keys: [(key: String, defaultTitle: String)] = [
        ("fajr", "Fajr"),
        ("sunrise", "Sunrise"),
        ("dhuhr", "Dhuhr"),
        ("jumuah", "Jumu'ah"),
        ("asr", "Asr"),
        ("maghrib", "Maghrib"),
        ("isha", "Isha")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(keys, id: \.key) { item in
                        LabeledContent(store.l(item.defaultTitle)) {
                            TextField(store.l(item.defaultTitle), text: Binding(
                                get: { names[item.key] ?? "" },
                                set: {
                                    names[item.key] = $0
                                    PrayerReminders.setCustomName($0, forKey: item.key)
                                }
                            ))
                            .multilineTextAlignment(.trailing)
                        }
                    }
                } header: {
                    Text(store.l("Custom Names"))
                } footer: {
                    Text(store.l("Leave blank to use default names. Changes appear in notifications, your schedule, and Home widgets."))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Button(store.l("Reset to Defaults"), role: .destructive) {
                    for item in keys {
                        names[item.key] = ""
                        PrayerReminders.setCustomName("", forKey: item.key)
                    }
                    H2Haptic.tap()
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Custom Names"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) {
                        Task { await PrayerReminders.refresh(language: store.appLanguage) }
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct PrayerAlarmsSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if PrayerAlarms.isAvailable {
                    ForEach(Prayer.allCases) { prayer in
                        PrayerAlarmToggle(prayer: prayer)
                            .listRowBackground(H2Theme.obsidianSurface)
                    }
                } else {
                    Text(store.l("AlarmKit prayer alarms are supported on iOS devices."))
                        .foregroundStyle(.secondary)
                        .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Prayer Alarms"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } } }
        }
    }
}

private struct PrayerWidgetsGuideSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HalalCard {
                        Label(store.l("Prayer Times Widget"), systemImage: "moon.stars.fill").h2Heading()
                        Text(store.l("Shows your current prayer, countdown to the next prayer, and all 5 obligatory prayers cleanly on your Home & Lock Screen."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    HalalCard {
                        Label(store.l("Dua & Prayer Widget"), systemImage: "hands.sparkles.fill").h2Heading()
                        Text(store.l("Rotating authentic duas that match only the faith modes you enabled in BUDget."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    HalalCard {
                        Label(store.l("Moon & Hijri Fasting Widget"), systemImage: "moonphase.waxing.crescent").h2Heading()
                        Text(store.l("Displays the live lunar phase, Hijri date, and Sunnah / White Days fasting reminders."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 12)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Widgets"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } } }
        }
    }
}

private struct PrayerSiriGuideSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HalalCard {
                        Label(store.l("Siri & Shortcuts"), systemImage: "mic.fill").h2Heading()
                        Text(store.l("Ask Siri to open BUDget straight to your dashboard, Qibla, or prayer log, or run Shortcuts automations."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 12)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Siri"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } } }
        }
    }
}

// MARK: - Prayers & duas

struct SavedPrayer: Codable, Identifiable, Hashable, Sendable {
    var faith: String, group: String, id: String, title: String, original: String, latin: String, meaning: String, source: String
    static let all: [SavedPrayer] = Bundle.main.url(forResource: "prayers", withExtension: "json").flatMap { try? JSONDecoder().decode([SavedPrayer].self, from: Data(contentsOf: $0)) } ?? []
    static func of(_ faith: Faith) -> [SavedPrayer] { all.filter { $0.faith == faith.rawValue } }
    var isRightToLeft: Bool { faith != "christian" }
}

/// A reminder someone made: a prayer, a dua or their own words, at a time they pick.
struct FaithRoutine: Codable, Identifiable, Equatable {
    var id = UUID()
    var faith: String
    var title: String
    /// Minutes after midnight.
    var minute = 9 * 60
    /// 1 is Sunday. Empty means every day.
    var weekdays: Set<Int> = []
    var prayerID: String?

    private static let key = "h2_faith_routines_v1"
    static var all: [FaithRoutine] {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([FaithRoutine].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }
}

struct FaithDoors: View {
    @EnvironmentObject private var store: AppDataStore
    let faith: Faith
    @State private var open: Door?
    private enum Door: String, Identifiable { case read, prayers, beads, direction, routines, asma, fasting; var id: String { rawValue } }

    var body: some View {
        let doors: [(Door, String, String, Color)] = [
            (.read, faith == .islamic ? "Quran" : faith == .jewish ? "Tanakh" : "Bible", "book.fill", .green),
            (.prayers, faith == .islamic ? "Duas" : "Prayers", "hands.sparkles.fill", H2Theme.pop(.orange)),
            (.beads, faith == .islamic ? "Tasbih" : "Counter", "circle.hexagongrid.fill", .purple)
        ] + (faith == .christian ? [] : [(.direction, faith == .islamic ? "Qibla" : "Jerusalem", "location.north.line.fill", .cyan)])
        + (faith == .islamic ? [(.asma, "99 Names", "sparkles", .yellow), (.fasting, "Fasting & Hijri", "calendar.badge.clock", .mint)] : [])
        + (faith == .christian ? [(.routines, "Reminders", "bell.fill", .pink)] : [])
        VStack(spacing: 12) {
        if faith == .islamic { NextPrayerCard { open = .routines } }
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(doors, id: \.0) { door in
                Button { open = door.0 } label: {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: door.2).font(.system(size: 28, weight: .bold)).foregroundStyle(door.3).frame(height: 34)
                        Text(store.l(door.1)).font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(H2Theme.primaryText).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading).padding(18)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 32, style: .continuous))
                }
                .buttonStyle(.h2Press)
            }
        }
        .padding(.horizontal)
        // An even grid, so the fifth one gets a row of its own.
        if faith == .jewish {
            Button { open = .routines } label: { HStack(spacing: 14) { Image(systemName: "bell.fill").font(.system(size: 24, weight: .bold)).foregroundStyle(.pink); Text(store.l("Reminders")).font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(H2Theme.primaryText); Spacer() }.padding(18).background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 32, style: .continuous)) }.buttonStyle(.h2Press).padding(.horizontal)
        }
        }
        .sheet(item: $open) { door in
            Group {
                switch door {
                case .read: ScriptureView(faith: faith)
                case .prayers: SavedPrayersView(faith: faith)
                case .beads: BeadsView(faith: faith)
                case .direction: QiblaFinderView(place: faith == .islamic ? .kaaba : .jerusalem)
                case .routines: RoutinesView(faith: faith)
                case .asma: AsmaUlHusnaView()
                case .fasting: SunnahFastingView()
                }
            }
            .h2Sheet(store)
        }
    }
}

struct SavedPrayersView: View {
    @EnvironmentObject private var store: AppDataStore
    let faith: Faith
    @AppStorage("h2_prayer_favourites_v1") private var favourites = ""
    @State private var search = ""
    @State private var reminding: FaithRoutine?
    @State private var showDeck = false

    var body: some View {
        let liked = Set(favourites.split(separator: ",").map(String.init))
        let all = SavedPrayer.of(faith).filter { search.isEmpty || "\($0.title) \($0.meaning) \($0.original) \($0.latin)".localizedCaseInsensitiveContains(search) }
        let groups = all.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        ToolPage(title: faith == .islamic ? "Duas" : "Prayers") {
            TextField(store.l("Search"), text: $search).font(.headline).padding(.horizontal, 22).frame(minHeight: 56).background(H2Theme.obsidianElevated, in: .capsule).padding(.horizontal)
            if faith == .islamic, search.isEmpty {
                HalalCard {
                    Button { showDeck = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "square.stack.3d.up.fill").font(.title2).foregroundStyle(store.activeAccent.primary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Guided Adhkar")).font(.system(.headline, design: .rounded, weight: .heavy))
                                Text(store.l("Morning, evening & after prayer step-by-step deck")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            section("Favourites", all.filter { liked.contains($0.id) }, liked)
            ForEach(groups, id: \.self) { group in section(group, all.filter { $0.group == group }, liked) }
            if faith == .islamic { Text(store.l("Arabic from Hisn al-Muslim and the Quran. The English is a plain meaning, not a replacement. Ask someone you trust if you're unsure.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 34) }
        }
        .sheet(item: $reminding) { RoutineEditor(routine: $0).h2Sheet(store) }
        .sheet(isPresented: $showDeck) { AdhkarDeckView().h2Sheet(store) }
    }

    @ViewBuilder private func section(_ title: String, _ list: [SavedPrayer], _ liked: Set<String>) -> some View {
        if !list.isEmpty {
            Text(store.l(title)).h2Heading().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 30).padding(.top, 8)
            ForEach(list) { prayer in
                HalalCard {
                    HStack {
                        Text(store.l(prayer.title)).font(.system(.headline, design: .rounded, weight: .heavy))
                        Spacer()
                        Button { favourites = (liked.contains(prayer.id) ? liked.subtracting([prayer.id]) : liked.union([prayer.id])).sorted().joined(separator: ","); H2Haptic.tap() } label: { Image(systemName: liked.contains(prayer.id) ? "heart.fill" : "heart").frame(width: 40, height: 40) }
                            .foregroundStyle(.pink).accessibilityLabel(store.l("Favourite"))
                    }
                    .buttonStyle(.plain)
                    Text(prayer.original)
                        .font(faith == .islamic ? .custom(ReaderView.quranFont, size: 28) : .system(size: prayer.isRightToLeft ? 27 : 19, weight: .semibold, design: prayer.isRightToLeft ? .default : .serif)).lineSpacing(prayer.isRightToLeft ? 12 : 5)
                        .multilineTextAlignment(prayer.isRightToLeft ? .trailing : .leading).frame(maxWidth: .infinity, alignment: prayer.isRightToLeft ? .trailing : .leading)
                        .environment(\.layoutDirection, .leftToRight).textSelection(.enabled)
                    if !prayer.latin.isEmpty { Text(prayer.latin).font(.subheadline.italic()).foregroundStyle(.secondary) }
                    if !prayer.meaning.isEmpty { Text(prayer.meaning).font(.subheadline) }
                    HStack {
                        Text(prayer.source).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { reminding = FaithRoutine(faith: faith.rawValue, title: prayer.title, prayerID: prayer.id) } label: { Label(store.l("Remind me"), systemImage: "bell.fill") }
                        ShareLink(item: [prayer.original, prayer.meaning, prayer.source].filter { !$0.isEmpty }.joined(separator: "\n\n")) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel(store.l("Share"))
                    }
                    .font(.caption.bold()).buttonStyle(.plain)
                }
            }
        }
    }
}

struct RoutinesView: View {
    @EnvironmentObject private var store: AppDataStore
    let faith: Faith
    @State private var routines = FaithRoutine.all
    @State private var editing: FaithRoutine?

    var body: some View {
        ToolPage(title: "Reminders") {
            HalalCard {
                CardHeader("My reminders", systemImage: "bell.fill") { editing = FaithRoutine(faith: faith.rawValue, title: "") }
                let mine = routines.filter { $0.faith == faith.rawValue }.sorted { $0.minute < $1.minute }
                if mine.isEmpty { Text(store.l("Add a time for a prayer, reading or anything you want to keep up.")).font(.subheadline).foregroundStyle(.secondary) }
                ForEach(mine) { routine in
                    Button { editing = routine } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) { Text(routine.title).font(.headline); Text(days(routine)).font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Text(RoutineEditor.date(routine.minute).formatted(date: .omitted, time: .shortened)).font(.headline)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            HalalCard {
                Text(store.l("Quick start")).h2Heading()
                ForEach(Self.ideas(faith), id: \.0) { idea in
                    Button { editing = FaithRoutine(faith: faith.rawValue, title: store.l(idea.0), minute: idea.1, weekdays: idea.2) } label: { HStack { Text(store.l(idea.0)); Spacer(); Image(systemName: "plus.circle.fill") }.font(.headline).contentShape(.rect) }.buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $editing, onDismiss: { routines = FaithRoutine.all }) { RoutineEditor(routine: $0).h2Sheet(store) }
    }

    static func ideas(_ faith: Faith) -> [(String, Int, Set<Int>)] {
        switch faith {
        case .islamic: [("Morning adhkar", 7 * 60, []), ("Evening adhkar", 17 * 60, []), ("Read some Quran", 21 * 60, []), ("Surah Al-Kahf", 10 * 60, [6]), ("Fast on Monday and Thursday", 20 * 60, [1, 4])]
        case .christian: [("Morning prayer", 7 * 60, []), ("Midday prayer", 12 * 60, []), ("Evening prayer", 21 * 60, []), ("Read the Bible", 20 * 60, []), ("Bible study", 19 * 60, [4])]
        case .jewish: [("Shacharit", 7 * 60 + 30, []), ("Mincha", 13 * 60 + 30, []), ("Maariv", 20 * 60, []), ("Weekly Torah portion", 19 * 60, [5]), ("Bedtime Shema", 22 * 60 + 30, [])]
        }
    }

    private func days(_ routine: FaithRoutine) -> String {
        routine.weekdays.isEmpty ? store.l("Every day") : routine.weekdays.sorted().map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
    }
}

private struct RoutineEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var routine: FaithRoutine
    static func date(_ minute: Int) -> Date { Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date() }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("What's it for?"), text: $routine.title)
                    DatePicker(store.l("At"), selection: Binding(get: { Self.date(routine.minute) }, set: { let p = Calendar.current.dateComponents([.hour, .minute], from: $0); routine.minute = (p.hour ?? 9) * 60 + (p.minute ?? 0) }), displayedComponents: .hourAndMinute)
                    Picker(store.l("Prayer to show"), selection: $routine.prayerID) {
                        Text(store.l("None")).tag(String?.none)
                        ForEach(SavedPrayer.all.filter { $0.faith == routine.faith }) { Text(store.l($0.title)).tag(String?.some($0.id)) }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                Section {
                    ForEach(1...7, id: \.self) { day in
                        Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(get: { routine.weekdays.contains(day) }, set: { if $0 { routine.weekdays.insert(day) } else { routine.weekdays.remove(day) } }))
                    }
                } footer: { Text(store.l("Leave them all off for every day.")) }
                .listRowBackground(H2Theme.obsidianSurface)
                if FaithRoutine.all.contains(where: { $0.id == routine.id }) {
                    Button(store.l("Delete"), role: .destructive) { FaithRoutine.all.removeAll { $0.id == routine.id }; finish() }.listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Reminder", canSave: !routine.title.trimmingCharacters(in: .whitespaces).isEmpty) {
                FaithRoutine.all = FaithRoutine.all.filter { $0.id != routine.id } + [routine]
                H2Haptic.success()
                finish()
            }
        }
    }

    private func finish() {
        Task {
            _ = await NotificationAndSecurityService.requestNotificationPermission()
            await FaithReminders.refresh(language: store.appLanguage)
        }
        dismiss()
    }
}
