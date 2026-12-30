import SceneKit
import SwiftUI

/// Beads to count on: a 3D string you pull, big numbers or one large button.
struct BeadPhrase: Identifiable, Hashable {
    var title: String, original: String, goal: Int
    var id: String { title }

    static func of(_ faith: Faith) -> [BeadPhrase] {
        switch faith {
        case .islamic: [
            .init(title: "Astaghfirullah", original: "أَسْتَغْفِرُ اللَّهَ", goal: 100), .init(title: "SubhanAllah", original: "سُبْحَانَ اللَّهِ", goal: 33), .init(title: "Alhamdulillah", original: "الْحَمْدُ لِلَّهِ", goal: 33),
            .init(title: "Allahu Akbar", original: "اللَّهُ أَكْبَرُ", goal: 34), .init(title: "La ilaha illa Allah", original: "لَا إِلَٰهَ إِلَّا اللَّهُ", goal: 100), .init(title: "SubhanAllahi wa bihamdihi", original: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", goal: 100),
            .init(title: "Salawat", original: "اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ", goal: 100), .init(title: "La hawla wa la quwwata illa billah", original: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", goal: 33)]
        case .christian: [.init(title: "Hail Mary", original: "Hail Mary, full of grace", goal: 10), .init(title: "Our Father", original: "Our Father, who art in heaven", goal: 5), .init(title: "Jesus Prayer", original: "Lord Jesus Christ, Son of God, have mercy on me", goal: 33), .init(title: "Glory Be", original: "Glory be to the Father", goal: 5)]
        case .jewish: [.init(title: "Modah ani / Modeh ani", original: "מוֹדֶה אֲנִי", goal: 1), .init(title: "Shema", original: "שְׁמַע יִשְׂרָאֵל", goal: 2), .init(title: "Psalms", original: "תְּהִלִּים", goal: 10), .init(title: "Todah", original: "תּוֹדָה", goal: 10)]
        }
    }
}

enum BeadStyle: String, CaseIterable, Identifiable {
    case wood, pearl, amber, emerald, onyx, rose
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var color: Color {
        switch self {
        case .wood: Color(red: 0.42, green: 0.23, blue: 0.12)
        case .pearl: Color(red: 0.95, green: 0.92, blue: 0.86)
        case .amber: Color(red: 0.94, green: 0.55, blue: 0.1)
        case .emerald: Color(red: 0.05, green: 0.5, blue: 0.32)
        case .onyx: Color(red: 0.07, green: 0.07, blue: 0.09)
        case .rose: Color(red: 0.9, green: 0.5, blue: 0.58)
        }
    }
    var shine: (metal: Double, rough: Double) { switch self { case .wood: (0, 0.65); case .pearl: (0.15, 0.15); case .amber: (0, 0.08); case .emerald: (0.1, 0.12); case .onyx: (0.3, 0.1); case .rose: (0.05, 0.2) } }
}

/// Counts for the day & all time, for each phrase.
enum BeadCount {
    private static let key = "h2_beads_v1"
    static func today(_ phrase: String, now: Date = Date()) -> Int { (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?["\(PrayerLog.key(now))|\(phrase)"] ?? 0 }
    static func total(_ phrase: String) -> Int { (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?["all|\(phrase)"] ?? 0 }
    static func add(_ amount: Int, _ phrase: String, now: Date = Date()) {
        let day = PrayerLog.key(now)
        // Older days are only kept in the total, so this never grows.
        var all = ((UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]).filter { $0.key.hasPrefix(day) || $0.key.hasPrefix("all|") }
        all["\(day)|\(phrase)"] = max(0, (all["\(day)|\(phrase)"] ?? 0) + amount)
        all["all|\(phrase)"] = max(0, (all["all|\(phrase)"] ?? 0) + amount)
        UserDefaults.standard.set(all, forKey: key)
    }
}

@MainActor
private final class BeadScene {
    let scene = SCNScene(), camera = SCNNode()
    private let string = SCNNode()
    private var beads: [SCNNode] = []
    private var moved = 0.0
    private let count = 15, gap = 0.98

    init(_ style: BeadStyle) {
        let glow = SCNNode()
        for index in 0..<count {
            let bead = SCNNode(geometry: SCNSphere(radius: 0.46))
            (bead.geometry as? SCNSphere)?.segmentCount = 48
            place(bead, Double(index - count / 2))
            beads.append(bead)
            string.addChildNode(bead)
        }
        scene.rootNode.addChildNode(string)
        restyle(style)
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 42
        camera.position = SCNVector3(x: 0, y: 0, z: 8.2)
        scene.rootNode.addChildNode(camera)
        for (type, power, position) in [(SCNLight.LightType.directional, 1_000, SCNVector3(x: -3, y: 5, z: 6)), (.omni, 500, SCNVector3(x: 4, y: -3, z: 5)), (.ambient, 350, SCNVector3Zero)] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = type
            light.light?.intensity = CGFloat(power)
            light.position = position
            if type == .directional { light.look(at: SCNVector3Zero) }
            scene.rootNode.addChildNode(light)
        }
        scene.rootNode.addChildNode(glow)
        scene.background.contents = PlatformColor.clear
    }

    /// A gentle hanging curve, with room in the middle where the next bead waits.
    private func place(_ bead: SCNNode, _ slot: Double) {
        let y = -slot * gap - (slot > 0.5 ? 0.7 : 0)
        bead.position = SCNVector3(x: .init(sin(y * 0.32) * 0.9), y: .init(y), z: .init(-abs(y) * 0.12))
    }

    func restyle(_ style: BeadStyle) {
        let material = SCNMaterial(), shine = style.shine
        material.lightingModel = .physicallyBased
        material.diffuse.contents = PlatformColor(style.color)
        material.metalness.contents = CGFloat(shine.metal)
        material.roughness.contents = CGFloat(shine.rough)
        material.clearCoat.contents = CGFloat(style == .wood ? 0.3 : 1)
        beads.forEach { $0.geometry?.materials = [material] }
    }

    func pull(forward: Bool = true) {
        moved += forward ? 1 : -1
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.22
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
        for (index, bead) in beads.enumerated() {
            let slot = (Double(index) + moved).truncatingRemainder(dividingBy: Double(count))
            let wrapped = (slot < 0 ? slot + Double(count) : slot) - Double(count / 2)
            // The one that goes back to the top jumps instead of flying past.
            if wrapped == Double(forward ? -(count / 2) : count - 1 - count / 2) {
                SCNTransaction.begin()
                SCNTransaction.disableActions = true
                place(bead, wrapped)
                SCNTransaction.commit()
            } else { place(bead, wrapped) }
        }
        SCNTransaction.commit()
    }
}

struct BeadsView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let faith: Faith
    @AppStorage("h2_beads_look_v1") private var look = "beads"
    @AppStorage("h2_beads_style_v1") private var style = BeadStyle.amber
    @AppStorage("h2_beads_haptic_v1") private var buzzes = true
    @AppStorage("h2_beads_own_v1") private var ownPhrase = ""
    @AppStorage("h2_beads_goal_v1") private var ownGoal = 0
    @State private var phrase: BeadPhrase?
    @State private var count = 0
    @State private var beads: BeadScene?
    @State private var dragged = false
    @State private var isSetting = false
    @State private var celebrating = false

    private var phrases: [BeadPhrase] { BeadPhrase.of(faith) + (ownPhrase.isEmpty ? [] : [BeadPhrase(title: ownPhrase, original: ownPhrase, goal: 33)]) }
    private var current: BeadPhrase { phrase ?? phrases[0] }
    private var goal: Int { ownGoal > 0 ? ownGoal : current.goal }

    var body: some View {
        ToolPage(title: faith == .islamic ? "Tasbih" : "Counter") {
            PillPicker(selection: Binding(get: { current }, set: { phrase = $0; count = BeadCount.today($0.title) }), options: phrases.map { ($0, $0.title) }).padding(.horizontal)
            Text(current.original).font(.system(size: 30, weight: .bold)).multilineTextAlignment(.center).padding(.horizontal)
            switch look {
            case "number": Button { step() } label: { Text("\(count)").font(.system(size: 170, weight: .heavy, design: .rounded)).tracking(-8).minimumScaleFactor(0.4).lineLimit(1).contentTransition(.numericText()).frame(maxWidth: .infinity, minHeight: 390).contentShape(.rect) }.buttonStyle(.plain)
            case "button":
                Button { step() } label: {
                    ZStack {
                        if celebrating && !reducesMotion {
                            Circle().stroke(style.color.opacity(0.6), lineWidth: 16).frame(width: 315, height: 315).blur(radius: 6)
                        }
                        Circle().fill(style.color.gradient).shadow(color: style.color.opacity(celebrating ? 0.85 : 0.5), radius: celebrating ? 40 : 30, y: 14)
                        Circle().stroke(.white.opacity(0.25), lineWidth: 10).padding(5)
                        Circle().trim(from: 0, to: progress).stroke(.white, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90)).padding(5)
                        Text("\(count)").font(.system(size: 92, weight: .heavy, design: .rounded)).contentTransition(.numericText()).foregroundStyle(style == .pearl ? .black : .white)
                    }
                    .frame(width: 290, height: 290).frame(minHeight: 390)
                    .scaleEffect(celebrating && !reducesMotion ? 1.05 : 1)
                }
                .buttonStyle(.plain)
            default:
                ZStack(alignment: .trailing) {
                    if let beads { ClearScene(scene: beads.scene, camera: beads.camera).frame(height: 430).allowsHitTesting(false) }
                    Text("\(count)").font(.system(size: 76, weight: .heavy, design: .rounded)).tracking(-3).contentTransition(.numericText()).padding(.trailing, 30)
                        .foregroundStyle(celebrating ? style.color : H2Theme.primaryText)
                }
                .frame(maxWidth: .infinity).contentShape(.rect)
                .onTapGesture { step() }
                .gesture(DragGesture(minimumDistance: 14).onChanged { if !dragged, $0.translation.height > 26 { dragged = true; step() } }.onEnded { _ in dragged = false })
                .accessibilityElement().accessibilityLabel("\(current.title), \(count)").accessibilityAddTraits(.isButton).accessibilityAction { step() }
            }
            ProgressView(value: progress).tint(store.activeAccent.primary).padding(.horizontal, 34)
            Text("\(count % max(goal, 1) == 0 && count > 0 ? goal : count % max(goal, 1)) / \(goal)").font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                pill("Undo", "arrow.uturn.backward") { guard count > 0 else { return }; count -= 1; BeadCount.add(-1, current.title); beads?.pull(forward: false) }
                pill("Start over", "arrow.counterclockwise") { BeadCount.add(-count, current.title); count = 0; H2Haptic.tap() }
                pill("Look", "paintpalette.fill") { isSetting = true }
            }
            .padding(.horizontal)
            HalalCard { HStack { HealthNumber("Today", BeadCount.today(current.title).formatted()); HealthNumber("All time", BeadCount.total(current.title).formatted()) } }.id(count)
        }
        .onAppear { count = BeadCount.today(current.title); if beads == nil { beads = BeadScene(style) } }
        .onChange(of: style) { _, new in beads?.restyle(new) }
        .sheet(isPresented: $isSetting) { settings.h2Sheet(store) }
    }

    private var progress: Double { count == 0 ? 0 : count % max(goal, 1) == 0 ? 1 : Double(count % max(goal, 1)) / Double(max(goal, 1)) }

    private func step() {
        withAnimation(.snappy(duration: 0.18)) { count += 1 }
        BeadCount.add(1, current.title)
        beads?.pull()
        if count % max(goal, 1) == 0 {
            if buzzes { H2Haptic.success() }
            if !reducesMotion {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { celebrating = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.easeOut(duration: 0.25)) { celebrating = false }
                }
            }
        } else if buzzes {
            H2Haptic.bead()
        }
    }

    private func pill(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Label(store.l(title), systemImage: icon).font(.system(.subheadline, design: .rounded, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 52).background(H2Theme.primaryText.opacity(0.1), in: .capsule) }.buttonStyle(.plain)
    }

    private var settings: some View {
        ToolPage(title: "Look") {
            HalalCard {
                Text(store.l("Style")).h2Heading()
                PillPicker(selection: $look, options: [("beads", store.l("3D beads")), ("number", store.l("Just the number")), ("button", store.l("Big button"))])
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 16) {
                    ForEach(BeadStyle.allCases) { item in
                        Button { style = item; H2Haptic.bead() } label: {
                            VStack { Circle().fill(RadialGradient(colors: [.white.opacity(0.7), item.color, item.color], center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: 40)).frame(width: 62, height: 62).overlay(Circle().stroke(store.activeAccent.primary, lineWidth: style == item ? 4 : 0).padding(-6)); Text(store.l(item.title)).font(.caption.bold()) }
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(style == item ? .isSelected : [])
                    }
                }
            }
            HalalCard {
                Text(store.l("Goal")).h2Heading()
                PillPicker(selection: $ownGoal, options: [(0, store.l("Usual")), (33, "33"), (99, "99"), (100, "100"), (500, "500"), (1_000, "1,000")])
                TextField(store.l("My own words"), text: $ownPhrase).font(.headline)
                Toggle(store.l("Feel each bead"), isOn: $buzzes).font(.headline)
            }
        }
    }
}
