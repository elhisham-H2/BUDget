import AudioToolbox
import SceneKit
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Beads to count on: a 3D string you pull, ring dial, minimal number, zen card or big button.
struct BeadPhrase: Identifiable, Hashable, Codable {
    var title: String
    var original: String
    var goal: Int
    var meaning: String? = nil
    var category: String? = nil

    var id: String { title }

    init(title: String, original: String, goal: Int, meaning: String? = nil, category: String? = nil) {
        self.title = title
        self.original = original
        self.goal = goal
        self.meaning = meaning
        self.category = category
    }

    static func of(_ faith: Faith) -> [BeadPhrase] {
        switch faith {
        case .islamic: [
            .init(
                title: "Fatima Tasbih (33·33·34)",
                original: "سُبْحَانَ اللَّهِ · الْحَمْدُ لِلَّهِ · اللَّهُ أَكْبَرُ",
                goal: 100,
                meaning: "33 SubhanAllah · 33 Alhamdulillah · 34 Allahu Akbar",
                category: "Routine"
            ),
            .init(
                title: "After-Prayer Sunnah (100)",
                original: "سُبْحَانَ اللَّهِ · الْحَمْدُ لِلَّهِ · اللَّهُ أَكْبَرُ · لَا إِلَٰهَ إِلَّا اللَّهُ",
                goal: 100,
                meaning: "33 · 33 · 33 + 1 complete Tahlil",
                category: "Routine"
            ),
            .init(
                title: "Astaghfirullah",
                original: "أَسْتَغْفِرُ اللَّهَ",
                goal: 100,
                meaning: "I seek forgiveness from Allah",
                category: "Dhikr"
            ),
            .init(
                title: "SubhanAllah",
                original: "سُبْحَانَ اللَّهِ",
                goal: 33,
                meaning: "Glory be to Allah",
                category: "Dhikr"
            ),
            .init(
                title: "Alhamdulillah",
                original: "الْحَمْدُ لِلَّهِ",
                goal: 33,
                meaning: "All praise belongs to Allah",
                category: "Dhikr"
            ),
            .init(
                title: "Allahu Akbar",
                original: "اللَّهُ أَكْبَرُ",
                goal: 34,
                meaning: "Allah is the Greatest",
                category: "Dhikr"
            ),
            .init(
                title: "La ilaha illa Allah",
                original: "لَا إِلَٰهَ إِلَّا اللَّهُ",
                goal: 100,
                meaning: "There is no deity worthy of worship except Allah",
                category: "Dhikr"
            ),
            .init(
                title: "SubhanAllahi wa bihamdihi",
                original: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ",
                goal: 100,
                meaning: "Glory and praise be to Allah",
                category: "Dhikr"
            ),
            .init(
                title: "Salawat",
                original: "اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ",
                goal: 100,
                meaning: "O Allah, send peace and blessings upon Muhammad",
                category: "Dhikr"
            ),
            .init(
                title: "La hawla wa la quwwata illa billah",
                original: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ",
                goal: 33,
                meaning: "There is no power nor strength except through Allah",
                category: "Dhikr"
            ),
            .init(
                title: "Free Counter",
                original: "ذِكْرُ اللَّهِ",
                goal: 0,
                meaning: "Unlimited open counter",
                category: "Free"
            )
        ]
        case .christian: [
            .init(title: "Hail Mary", original: "Hail Mary, full of grace", goal: 10, meaning: "One decade of prayer", category: "Rosary"),
            .init(title: "Our Father", original: "Our Father, who art in heaven", goal: 5, meaning: "The Lord's Prayer", category: "Prayer"),
            .init(title: "Jesus Prayer", original: "Lord Jesus Christ, Son of God, have mercy on me", goal: 33, meaning: "Traditional contemplative prayer", category: "Prayer"),
            .init(title: "Glory Be", original: "Glory be to the Father", goal: 5, meaning: "Doxology", category: "Prayer"),
            .init(title: "Free Counter", original: "Open Prayer Counter", goal: 0, meaning: "Unlimited open counter", category: "Free")
        ]
        case .jewish: [
            .init(title: "Modah ani / Modeh ani", original: "מוֹדֶה אֲנִי", goal: 1, meaning: "Morning gratitude", category: "Prayer"),
            .init(title: "Shema", original: "שְׁמַע יִשְׂרָאֵל", goal: 2, meaning: "Hear, O Israel", category: "Prayer"),
            .init(title: "Psalms", original: "תְּהִלִּים", goal: 10, meaning: "Tehillim chapters", category: "Study"),
            .init(title: "Todah", original: "תּוֹדָה", goal: 10, meaning: "Gratitude reflections", category: "Prayer"),
            .init(title: "Free Counter", original: "סְפִירָה חוֹפְשִׁית", goal: 0, meaning: "Unlimited open counter", category: "Free")
        ]
        }
    }

    static let fatimaSteps: [(title: String, arabic: String, target: Int)] = [
        ("SubhanAllah", "سُبْحَانَ اللَّهِ", 33),
        ("Alhamdulillah", "الْحَمْدُ لِلَّهِ", 33),
        ("Allahu Akbar", "اللَّهُ أَكْبَرُ", 34)
    ]

    static let afterPrayerSteps: [(title: String, arabic: String, target: Int)] = [
        ("SubhanAllah", "سُبْحَانَ اللَّهِ", 33),
        ("Alhamdulillah", "الْحَمْدُ لِلَّهِ", 33),
        ("Allahu Akbar", "اللَّهُ أَكْبَرُ", 33),
        ("Tahlil", "لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ", 1)
    ]

    static func fatimaStage(for count: Int) -> (stepIndex: Int, title: String, arabic: String, stepCount: Int, stepTarget: Int) {
        let cycle = count % 100
        if cycle == 0 && count > 0 {
            let last = fatimaSteps[2]
            return (2, last.title, last.arabic, last.target, last.target)
        }
        if cycle < 33 {
            let s = fatimaSteps[0]
            return (0, s.title, s.arabic, cycle, s.target)
        } else if cycle < 66 {
            let s = fatimaSteps[1]
            return (1, s.title, s.arabic, cycle - 33, s.target)
        } else {
            let s = fatimaSteps[2]
            return (2, s.title, s.arabic, cycle - 66, s.target)
        }
    }

    static func afterPrayerStage(for count: Int) -> (stepIndex: Int, title: String, arabic: String, stepCount: Int, stepTarget: Int) {
        let cycle = count % 100
        if cycle == 0 && count > 0 {
            let last = afterPrayerSteps[3]
            return (3, last.title, last.arabic, last.target, last.target)
        }
        if cycle < 33 {
            let s = afterPrayerSteps[0]
            return (0, s.title, s.arabic, cycle, s.target)
        } else if cycle < 66 {
            let s = afterPrayerSteps[1]
            return (1, s.title, s.arabic, cycle - 33, s.target)
        } else if cycle < 99 {
            let s = afterPrayerSteps[2]
            return (2, s.title, s.arabic, cycle - 66, s.target)
        } else {
            let s = afterPrayerSteps[3]
            return (3, s.title, s.arabic, 1, s.target)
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
    var shine: (metal: Double, rough: Double) {
        switch self {
        case .wood: (0, 0.65)
        case .pearl: (0.15, 0.15)
        case .amber: (0, 0.08)
        case .emerald: (0.1, 0.12)
        case .onyx: (0.3, 0.1)
        case .rose: (0.05, 0.2)
        }
    }
}

/// Counts for the day & all time, for each phrase.
enum BeadCount {
    private static let key = "h2_beads_v1"
    static func today(_ phrase: String, now: Date = Date()) -> Int {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?["\(PrayerLog.key(now))|\(phrase)"] ?? 0
    }
    static func total(_ phrase: String) -> Int {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?["all|\(phrase)"] ?? 0
    }
    static func todayGrandTotal(now: Date = Date()) -> Int {
        let dayPrefix = "\(PrayerLog.key(now))|"
        let dict = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        return dict.reduce(0) { $0 + ($1.key.hasPrefix(dayPrefix) ? $1.value : 0) }
    }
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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let faith: Faith

    @AppStorage("h2_beads_look_v1") private var look = "beads"
    @AppStorage("h2_beads_style_v1") private var style = BeadStyle.amber
    @AppStorage("h2_beads_haptic_v1") private var buzzes = true
    @AppStorage("h2_beads_sound_v1") private var clickSound = false
    @AppStorage("h2_beads_awake_v1") private var keepScreenAwake = true
    @AppStorage("h2_beads_own_v1") private var ownPhrase = ""
    @AppStorage("h2_beads_custom_list_v2") private var customListData = Data()
    @AppStorage("h2_beads_goal_v1") private var ownGoal = 0
    @AppStorage("h2_beads_selected_title_v1") private var selectedTitle = ""

    @State private var phrase: BeadPhrase?
    @State private var count = 0
    @State private var beads: BeadScene?
    @State private var dragged = false
    @State private var isSetting = false
    @State private var isPickingPhrase = false
    @State private var celebrating = false

    @State private var newCustomTitle = ""
    @State private var newCustomOriginal = ""
    @State private var newCustomMeaning = ""
    @State private var newCustomGoal = 33
    @State private var editingCustomID: String?

    private var savedCustomPhrases: [BeadPhrase] {
        var list = (try? JSONDecoder().decode([BeadPhrase].self, from: customListData)) ?? []
        if !ownPhrase.isEmpty && !list.contains(where: { $0.title == ownPhrase }) {
            list.append(BeadPhrase(title: ownPhrase, original: ownPhrase, goal: 33, category: "Custom"))
        }
        return list
    }

    private func saveCustomPhrases(_ items: [BeadPhrase]) {
        if let data = try? JSONEncoder().encode(items) {
            customListData = data
        }
    }

    private var phrases: [BeadPhrase] { BeadPhrase.of(faith) + savedCustomPhrases }
    private var current: BeadPhrase {
        if let phrase { return phrase }
        if !selectedTitle.isEmpty, let matched = phrases.first(where: { $0.title == selectedTitle }) {
            return matched
        }
        return phrases[0]
    }
    private var isFatimaMode: Bool { current.title.hasPrefix("Fatima Tasbih") }
    private var isAfterPrayerMode: Bool { current.title.hasPrefix("After-Prayer Sunnah") }
    private var isSequenceMode: Bool { isFatimaMode || isAfterPrayerMode }
    private var goal: Int {
        if isSequenceMode { return 100 }
        if ownGoal == -1 { return 0 }
        return ownGoal > 0 ? ownGoal : current.goal
    }
    private var roundsCompleted: Int { goal > 0 ? count / goal : 0 }
    private var isWideLayout: Bool { verticalSizeClass == .compact || horizontalSizeClass == .regular }

    private var activeStage: (stepIndex: Int, title: String, arabic: String, stepCount: Int, stepTarget: Int) {
        if isAfterPrayerMode {
            return BeadPhrase.afterPrayerStage(for: count)
        }
        return BeadPhrase.fatimaStage(for: count)
    }

    private var progress: Double {
        guard goal > 0 else { return 0 }
        if count == 0 { return 0 }
        return count % goal == 0 ? 1 : Double(count % goal) / Double(goal)
    }

    var body: some View {
        ToolPage(title: faith == .islamic ? "Tasbih" : "Counter") {
            if isWideLayout {
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 14) {
                        dhikrHeaderCard
                        progressSummary
                        actionControls
                        statsFooterCard
                    }
                    .frame(maxWidth: .infinity)

                    interactiveStage(height: verticalSizeClass == .compact ? 290 : 410)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal)
            } else {
                VStack(spacing: 14) {
                    dhikrHeaderCard
                        .padding(.horizontal)

                    interactiveStage(height: 360)

                    progressSummary
                        .padding(.horizontal, 26)

                    actionControls
                        .padding(.horizontal)

                    statsFooterCard
                }
            }
        }
        .onAppear {
            syncPhraseState()
            if beads == nil { beads = BeadScene(style) }
            updateIdleTimer(active: true)
        }
        .onDisappear {
            updateIdleTimer(active: false)
        }
        .onChange(of: current.title) { _, _ in syncPhraseState() }
        .onChange(of: keepScreenAwake) { _, newValue in updateIdleTimer(active: newValue) }
        .onChange(of: style) { _, new in beads?.restyle(new) }
        .sheet(isPresented: $isPickingPhrase) { phrasePickerSheet.h2Sheet(store) }
        .sheet(isPresented: $isSetting) { settings.h2Sheet(store) }
    }

    private var dhikrHeaderCard: some View {
        Button {
            H2Haptic.tap()
            isPickingPhrase = true
        } label: {
            VStack(spacing: 8) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text(store.l(current.title))
                            .font(.subheadline.weight(.heavy))
                            .lineLimit(1)
                    }
                    Spacer()
                    if roundsCompleted > 0 {
                        Text("\(roundsCompleted) \(store.l(roundsCompleted == 1 ? "round" : "rounds"))")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.22), in: .capsule)
                            .foregroundStyle(.green)
                    }
                    Label(store.l("Change"), systemImage: "chevron.up.chevron.down")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }

                if isSequenceMode {
                    let stage = activeStage
                    let steps = isAfterPrayerMode
                        ? BeadPhrase.afterPrayerSteps.map { ($0.title, $0.target) }
                        : BeadPhrase.fatimaSteps.map { ($0.title, $0.target) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(steps.enumerated()), id: \.offset) { idx, item in
                                Text("\(item.0) (\(item.1))")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(idx == stage.stepIndex ? store.activeAccent.primary.opacity(0.28) : (idx < stage.stepIndex ? Color.green.opacity(0.2) : H2Theme.obsidianElevated))
                                    .foregroundStyle(idx == stage.stepIndex ? store.activeAccent.inkHighlight : (idx < stage.stepIndex ? .green : .secondary))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    Text(stage.arabic)
                        .font(faith == .islamic ? .custom("AmiriQuran-Regular", size: 30) : .system(size: 26, weight: .bold))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                    Text("\(stage.stepCount) / \(stage.stepTarget) · \(stage.title)")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                } else {
                    Text(current.original)
                        .font(faith == .islamic ? .custom("AmiriQuran-Regular", size: 30) : .system(size: 26, weight: .bold))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                    if let meaning = current.meaning, !meaning.isEmpty {
                        Text(store.l(meaning))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent, glow: celebrating ? 0.35 : 0.08)
        }
        .buttonStyle(.plain)
        .accessibilityHint(store.l("Double tap to switch dhikr or tasbih routine"))
    }

    @ViewBuilder
    private func interactiveStage(height: CGFloat) -> some View {
        switch look {
        case "number":
            Button { step() } label: {
                VStack(spacing: 6) {
                    Text("\(count)")
                        .font(.system(size: min(170, height * 0.48), weight: .heavy, design: .rounded))
                        .tracking(-6)
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                    Text(store.l("Tap to count · Swipe up to undo"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: height)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .gesture(swipeGesture)
        case "ring":
            let ringSize = min(270, height - 30)
            Button { step() } label: {
                ZStack {
                    Circle()
                        .stroke(style.color.opacity(0.18), lineWidth: 22)
                    Circle()
                        .trim(from: 0, to: goal > 0 ? progress : (count > 0 ? 1 : 0))
                        .stroke(
                            LinearGradient(colors: [style.color, store.activeAccent.inkHighlight], startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: 22, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 4) {
                        Text("\(count)")
                            .font(.system(size: min(82, ringSize * 0.32), weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                            .foregroundStyle(H2Theme.primaryText)
                        if goal > 0 {
                            Text("\(Int((progress * 100).rounded()))% \(store.l("of")) \(goal)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        } else {
                            Text(store.l("Open count"))
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: ringSize, height: ringSize)
                .frame(maxWidth: .infinity, minHeight: height)
                .contentShape(.rect)
                .scaleEffect(celebrating && !reducesMotion ? 1.04 : 1)
            }
            .buttonStyle(.plain)
            .gesture(swipeGesture)
        case "card":
            Button { step() } label: {
                VStack(spacing: 14) {
                    Text(isSequenceMode ? activeStage.arabic : current.original)
                        .font(faith == .islamic ? .custom("AmiriQuran-Regular", size: 34) : .system(size: 30, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text("\(count)")
                        .font(.system(size: 86, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                        .foregroundStyle(style.color)
                    Text(store.l("Tap anywhere on card to count"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: height - 20)
                .padding(22)
                .h2ObsidianCard(cornerRadius: 28, accent: store.activeAccent, glow: celebrating ? 0.45 : 0.15)
                .padding(.horizontal)
            }
            .buttonStyle(.plain)
            .gesture(swipeGesture)
        case "button":
            let buttonSize = min(285, height - 24)
            Button { step() } label: {
                ZStack {
                    if celebrating && !reducesMotion {
                        Circle().stroke(style.color.opacity(0.6), lineWidth: 16).frame(width: buttonSize + 24, height: buttonSize + 24).blur(radius: 6)
                    }
                    Circle().fill(style.color.gradient).shadow(color: style.color.opacity(celebrating ? 0.85 : 0.5), radius: celebrating ? 40 : 28, y: 12)
                    Circle().stroke(.white.opacity(0.25), lineWidth: 10).padding(5)
                    Circle().trim(from: 0, to: goal > 0 ? progress : (count > 0 ? 1 : 0))
                        .stroke(.white, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(5)
                    Text("\(count)")
                        .font(.system(size: min(92, buttonSize * 0.34), weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                        .foregroundStyle(style == .pearl ? .black : .white)
                }
                .frame(width: buttonSize, height: buttonSize)
                .frame(maxWidth: .infinity, minHeight: height)
                .contentShape(.rect)
                .scaleEffect(celebrating && !reducesMotion ? 1.05 : 1)
            }
            .buttonStyle(.plain)
            .gesture(swipeGesture)
        default:
            ZStack(alignment: .trailing) {
                if let beads { ClearScene(scene: beads.scene, camera: beads.camera).frame(height: height).allowsHitTesting(false) }
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(count)")
                        .font(.system(size: 74, weight: .heavy, design: .rounded))
                        .tracking(-3)
                        .contentTransition(.numericText())
                        .foregroundStyle(celebrating ? style.color : H2Theme.primaryText)
                    Text(store.l("Pull down or tap"))
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
                .padding(.trailing, 28)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .onTapGesture { step() }
            .gesture(swipeGesture)
            .accessibilityElement()
            .accessibilityLabel("\(current.title), \(count)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { step() }
        }
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                guard !dragged else { return }
                if value.translation.height > 26 {
                    dragged = true
                    step()
                } else if value.translation.height < -32 {
                    dragged = true
                    undoOne()
                }
            }
            .onEnded { _ in dragged = false }
    }

    @ViewBuilder
    private var progressSummary: some View {
        if goal > 0 {
            VStack(spacing: 6) {
                ProgressView(value: progress).tint(store.activeAccent.primary)
                let remainderCount = count % max(goal, 1) == 0 && count > 0 ? goal : count % max(goal, 1)
                Text("\(remainderCount) / \(goal)")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(.secondary)
            }
        } else {
            Text(store.l("Free Counter · No limit"))
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        }
    }

    private var actionControls: some View {
        HStack(spacing: 10) {
            pill("Undo", "arrow.uturn.backward") { undoOne() }
            pill("Start over", "arrow.counterclockwise") {
                BeadCount.add(-count, current.title)
                count = 0
                BudgetSharedBridge.setTasbihState(phrase: current.title, count: 0, goal: goal)
                H2Haptic.tap()
            }
            pill("Look", "slider.horizontal.3") { isSetting = true }
        }
    }

    private var statsFooterCard: some View {
        HalalCard {
            HStack {
                HealthNumber("Today", BeadCount.today(current.title).formatted())
                HealthNumber("All time", BeadCount.total(current.title).formatted())
                if faith == .islamic {
                    HealthNumber("All dhikr", BeadCount.todayGrandTotal().formatted())
                }
            }
        }
        .id(count)
    }

    private func syncPhraseState() {
        selectedTitle = current.title
        count = BeadCount.today(current.title)
        BudgetSharedBridge.setTasbihState(phrase: current.title, count: count, goal: goal)
    }

    private func undoOne() {
        guard count > 0 else { return }
        withAnimation(.snappy(duration: 0.16)) { count -= 1 }
        BeadCount.add(-1, current.title)
        BudgetSharedBridge.setTasbihState(phrase: current.title, count: count, goal: goal)
        beads?.pull(forward: false)
        H2Haptic.tap(0.5)
    }

    private func step() {
        let prev = count
        withAnimation(.snappy(duration: 0.18)) { count += 1 }
        BeadCount.add(1, current.title)
        BudgetSharedBridge.setTasbihState(phrase: current.title, count: count, goal: goal)
        beads?.pull()

        let cycleHit = goal > 0 && count % goal == 0
        let sequenceTransition = isSequenceMode && ((prev % 100 == 32) || (prev % 100 == 65) || (isAfterPrayerMode && prev % 100 == 98))
        if cycleHit || sequenceTransition {
            if buzzes { H2Haptic.success() }
            playBeadSound(milestone: true)
            if !reducesMotion {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { celebrating = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.easeOut(duration: 0.25)) { celebrating = false }
                }
            }
        } else {
            if buzzes { H2Haptic.bead() }
            playBeadSound(milestone: false)
        }
    }

    private func playBeadSound(milestone: Bool) {
        guard clickSound else { return }
        #if os(iOS)
        AudioServicesPlaySystemSound(milestone ? 1057 : 1104)
        #endif
    }

    private func updateIdleTimer(active: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = active && keepScreenAwake
        #endif
    }

    private func pill(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(store.l(title), systemImage: icon)
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(H2Theme.primaryText.opacity(0.1), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private var phrasePickerSheet: some View {
        ToolPage(title: faith == .islamic ? "Choose Dhikr" : "Choose Prayer") {
            let builtIn = BeadPhrase.of(faith)
            let routines = builtIn.filter { $0.category == "Routine" || $0.category == "Free" || $0.category == "Rosary" }
            let individuals = builtIn.filter { !routines.contains($0) }

            if !routines.isEmpty {
                HalalCard {
                    Text(store.l("Routines & Modes")).h2Heading()
                    ForEach(routines) { item in
                        phraseRow(item)
                    }
                }
            }

            HalalCard {
                Text(store.l("Individual Phrases")).h2Heading()
                ForEach(individuals) { item in
                    phraseRow(item)
                }
            }

            if !savedCustomPhrases.isEmpty {
                HalalCard {
                    Text(store.l("Saved Custom Dhikrs")).h2Heading()
                    ForEach(savedCustomPhrases) { item in
                        phraseRow(item)
                    }
                }
            }

            HalalCard {
                Button {
                    isPickingPhrase = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { isSetting = true }
                } label: {
                    Label(store.l("Add or edit custom dhikr"), systemImage: "plus.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
        }
    }

    private func phraseRow(_ item: BeadPhrase) -> some View {
        let isSelected = item.title == current.title
        let todayCount = BeadCount.today(item.title)
        return Button {
            phrase = item
            selectedTitle = item.title
            count = todayCount
            BudgetSharedBridge.setTasbihState(phrase: item.title, count: count, goal: item.goal)
            H2Haptic.tap()
            isPickingPhrase = false
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(store.l(item.title))
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(isSelected ? store.activeAccent.inkHighlight : H2Theme.primaryText)
                        if item.goal > 0 {
                            Text("· \(item.goal)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(item.original)
                        .font(faith == .islamic ? .custom("AmiriQuran-Regular", size: 17) : .caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let meaning = item.meaning, !meaning.isEmpty {
                        Text(store.l(meaning))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if todayCount > 0 {
                    Text("\(todayCount)")
                        .font(.caption.bold().monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(H2Theme.obsidianElevated, in: .capsule)
                        .foregroundStyle(.secondary)
                }
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(store.activeAccent.primary)
                }
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var settings: some View {
        ToolPage(title: "Look") {
            HalalCard {
                Text(store.l("Style")).h2Heading()
                PillPicker(selection: $look, options: [
                    ("beads", store.l("3D Beads")),
                    ("ring", store.l("Ring Dial")),
                    ("number", store.l("Minimal")),
                    ("button", store.l("Big Button")),
                    ("card", store.l("Zen Card"))
                ])
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 16) {
                    ForEach(BeadStyle.allCases) { item in
                        Button { style = item; H2Haptic.bead() } label: {
                            VStack {
                                Circle()
                                    .fill(RadialGradient(colors: [.white.opacity(0.7), item.color, item.color], center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: 40))
                                    .frame(width: 62, height: 62)
                                    .overlay(Circle().stroke(store.activeAccent.primary, lineWidth: style == item ? 4 : 0).padding(-6))
                                Text(store.l(item.title)).font(.caption.bold())
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(style == item ? .isSelected : [])
                    }
                }
            }

            HalalCard {
                Text(store.l("Goal & Feel")).h2Heading()
                PillPicker(selection: $ownGoal, options: [
                    (0, store.l("Usual")),
                    (33, "33"),
                    (99, "99"),
                    (100, "100"),
                    (500, "500"),
                    (1_000, "1,000"),
                    (-1, store.l("Unlimited"))
                ])
                Toggle(store.l("Feel each bead"), isOn: $buzzes)
                    .font(.headline)
                    .tint(store.activeAccent.primary)
                Toggle(store.l("Bead click & milestone chime"), isOn: $clickSound)
                    .font(.headline)
                    .tint(store.activeAccent.primary)
                Toggle(store.l("Keep screen awake"), isOn: $keepScreenAwake)
                    .font(.headline)
                    .tint(store.activeAccent.primary)
            }

            HalalCard {
                Text(store.l(editingCustomID == nil ? "Saved Custom Dhikrs" : "Edit Custom Dhikr")).h2Heading()
                VStack(alignment: .leading, spacing: 8) {
                    TextField(store.l("Label (e.g. Dua Yunus)"), text: $newCustomTitle)
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    TextField(store.l("Arabic / Text (optional)"), text: $newCustomOriginal)
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    TextField(store.l("Meaning (optional)"), text: $newCustomMeaning)
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    Stepper("\(store.l("Target")): \(newCustomGoal)", value: $newCustomGoal, in: 1...10_000)

                    HStack(spacing: 10) {
                        Button(store.l(editingCustomID == nil ? "Add Custom Dhikr" : "Save Changes")) {
                            let clean = newCustomTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            var list = savedCustomPhrases.filter { $0.id != editingCustomID && $0.title != clean }
                            let orig = newCustomOriginal.trimmingCharacters(in: .whitespacesAndNewlines)
                            let meaning = newCustomMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
                            let item = BeadPhrase(
                                title: clean,
                                original: orig.isEmpty ? clean : orig,
                                goal: newCustomGoal,
                                meaning: meaning.isEmpty ? nil : meaning,
                                category: "Custom"
                            )
                            list.append(item)
                            saveCustomPhrases(list)
                            if editingCustomID == current.id {
                                phrase = item
                                selectedTitle = item.title
                            }
                            clearCustomDraft()
                            H2Haptic.success()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                        .disabled(newCustomTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if editingCustomID != nil {
                            Button(store.l("Cancel")) { clearCustomDraft() }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                if !savedCustomPhrases.isEmpty {
                    Divider()
                    ForEach(savedCustomPhrases) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.subheadline.bold())
                                Text("\(store.l("Target")) \(item.goal)").font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                editingCustomID = item.id
                                newCustomTitle = item.title
                                newCustomOriginal = item.original
                                newCustomMeaning = item.meaning ?? ""
                                newCustomGoal = item.goal
                            } label: {
                                Image(systemName: "pencil").foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 8)
                            Button {
                                var list = savedCustomPhrases
                                list.removeAll { $0.id == item.id }
                                if item.title == ownPhrase { ownPhrase = "" }
                                if item.id == editingCustomID { clearCustomDraft() }
                                saveCustomPhrases(list)
                            } label: {
                                Image(systemName: "trash").foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func clearCustomDraft() {
        editingCustomID = nil
        newCustomTitle = ""
        newCustomOriginal = ""
        newCustomMeaning = ""
        newCustomGoal = 33
    }
}
