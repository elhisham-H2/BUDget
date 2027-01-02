import SwiftUI

/// How Buddy feels. His face is drawn here, so every colour & holiday outfit can smile, wink, worry, blink or sleep.
enum BuddyMood: Equatable { case smile, happy, wink, worried, asleep }

struct BuddyFace: View {
    var mood: BuddyMood = .smile
    var ink = Color(red: 0.04, green: 0.04, blue: 0.05)
    var glint = Color.white
    var isBlinking = false

    var body: some View {
        Canvas { context, size in
            // One unit is one point of the original drawing.
            let unit = size.width * 0.9 / 560
            context.translateBy(x: size.width * 0.4859, y: size.height * 0.59)
            context.scaleBy(x: unit, y: unit)

            func line(_ width: CGFloat, _ draw: (inout Path) -> Void) {
                var path = Path()
                draw(&path)
                context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            func curve(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint, _ width: CGFloat) {
                line(width) { $0.move(to: from); $0.addQuadCurve(to: to, control: control) }
            }
            func openEye(at x: CGFloat) {
                if isBlinking {
                    curve(CGPoint(x: x - 25, y: -18), CGPoint(x: x, y: -12), CGPoint(x: x + 25, y: -18), 15)
                } else {
                    context.fill(Path(roundedRect: CGRect(x: x - 25, y: -58, width: 50, height: 80), cornerRadius: 25), with: .color(ink))
                    context.fill(Path(ellipseIn: CGRect(x: x - 3, y: -48, width: 22, height: 22)), with: .color(glint))
                }
            }
            func openEyes() {
                for x in [-52.0, 52] { openEye(at: x) }
            }
            func blushCheeks(opacity: Double = 0.42) {
                let cheek = Color(red: 1.0, green: 0.44, blue: 0.58).opacity(opacity)
                for x in [-92.0, 92.0] {
                    context.fill(Path(ellipseIn: CGRect(x: x - 24, y: 12, width: 48, height: 26)), with: .color(cheek))
                }
            }

            switch mood {
            case .smile:
                openEyes()
                curve(CGPoint(x: -36, y: 34), CGPoint(x: 0, y: 68), CGPoint(x: 36, y: 34), 17)
            case .happy:
                blushCheeks(opacity: 0.38)
                for x in [-52.0, 52] { curve(CGPoint(x: x - 27, y: -14), CGPoint(x: x, y: -52), CGPoint(x: x + 27, y: -14), 18) }
                var mouth = Path()
                mouth.move(to: CGPoint(x: -34, y: 20))
                mouth.addLine(to: CGPoint(x: 34, y: 20))
                mouth.addQuadCurve(to: CGPoint(x: 0, y: 62), control: CGPoint(x: 30, y: 62))
                mouth.addQuadCurve(to: CGPoint(x: -34, y: 20), control: CGPoint(x: -30, y: 62))
                context.fill(mouth, with: .color(ink))
                context.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 8, lineJoin: .round))
                context.fill(Path(ellipseIn: CGRect(x: -15, y: 46, width: 30, height: 14)), with: .color(Color(red: 0.48, green: 0.91, blue: 0.64)))
            case .wink:
                blushCheeks(opacity: 0.46)
                openEye(at: -52)
                curve(CGPoint(x: 25, y: -16), CGPoint(x: 52, y: -50), CGPoint(x: 79, y: -16), 18)
                curve(CGPoint(x: -34, y: 32), CGPoint(x: 4, y: 74), CGPoint(x: 42, y: 26), 17)
            case .worried:
                openEyes()
                line(14) { $0.move(to: CGPoint(x: -84, y: -76)); $0.addLine(to: CGPoint(x: -38, y: -96)) }
                line(14) { $0.move(to: CGPoint(x: 84, y: -76)); $0.addLine(to: CGPoint(x: 38, y: -96)) }
                curve(CGPoint(x: -26, y: 52), CGPoint(x: 0, y: 32), CGPoint(x: 26, y: 52), 16)
            case .asleep:
                for x in [-52.0, 52] { curve(CGPoint(x: x - 28, y: -28), CGPoint(x: x, y: 6), CGPoint(x: x + 28, y: -28), 18) }
                context.fill(Path(ellipseIn: CGRect(x: -13, y: 27, width: 26, height: 30)), with: .color(ink))
            }
        }
        .accessibilityHidden(true)
    }
}

/// How far Buddy's plant has grown.
enum BuddyGrowth {
    /// 0 resting, 1 sprout, 2 leafy, 3 flower, 4 in full bloom. It's how long the money that's left would last.
    static func stage(left: Double, monthly: Double, savings: Double = 0) -> Int {
        guard left > 0 else { return 0 }
        let months = (left + max(0, savings)) / max(monthly, 1)
        return months >= 3 ? 4 : months >= 1 ? 3 : months >= 0.35 ? 2 : 1
    }
    static let names = ["Resting", "Sprout", "Leafy", "In flower", "Full bloom"]
}

/// What Buddy puts on for the weather.
enum BuddyWear: String, Equatable, Sendable { case sunglasses, chilly }

/// Leaves, a flower & then coins on Buddy's sprout. It grows with what's put aside.
struct BuddyCrown: View {
    /// 0 is resting & 4 is in full bloom.
    let stage: Int

    var body: some View {
        Canvas { context, size in
            let unit = size.width / 336
            context.scaleBy(x: unit, y: unit)
            let green = Color(red: 0.42, green: 0.84, blue: 0.5), dark = Color(red: 0.2, green: 0.62, blue: 0.36)
            func leaf(_ x: CGFloat, _ y: CGFloat, _ length: CGFloat, _ turn: Double) {
                var part = context
                part.translateBy(x: x, y: y)
                part.rotate(by: .degrees(turn))
                var path = Path()
                path.move(to: .zero)
                path.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.5, y: -length * 0.55))
                path.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.5, y: length * 0.3))
                part.fill(path, with: .linearGradient(Gradient(colors: [green, dark]), startPoint: .zero, endPoint: CGPoint(x: length, y: 10)))
            }
            let base: CGFloat = 212, top: CGFloat = stage >= 4 ? 62 : 112
            if stage >= 3 {
                var stem = Path()
                stem.move(to: CGPoint(x: 160, y: base))
                stem.addQuadCurve(to: CGPoint(x: 162, y: top), control: CGPoint(x: stage >= 4 ? 176 : 170, y: (base + top) / 2))
                context.stroke(stem, with: .color(dark), style: StrokeStyle(lineWidth: 11, lineCap: .round))
            }
            if stage >= 2 { leaf(158, base - 6, 74, -156); leaf(164, base - 6, 74, -24) }
            if stage >= 4 {
                leaf(166, 138, 56, -148); leaf(168, 138, 56, -32)
                for (x, y) in [(96.0, 178.0), (236, 176)] {
                    let coin = CGRect(x: x - 17, y: y - 17, width: 34, height: 34)
                    context.fill(Path(ellipseIn: coin), with: .color(Color(red: 1, green: 0.76, blue: 0.2)))
                    context.stroke(Path(ellipseIn: coin.insetBy(dx: 5, dy: 5)), with: .color(Color(red: 0.86, green: 0.55, blue: 0.08)), lineWidth: 3)
                }
            }
            if stage >= 3 {
                let size: CGFloat = stage >= 4 ? 19 : 15
                for petal in 0..<6 {
                    let angle = Double(petal) * .pi / 3
                    context.fill(Path(ellipseIn: CGRect(x: 162 + cos(angle) * size - size * 0.86, y: top + sin(angle) * size - size * 0.86, width: size * 1.72, height: size * 1.72)), with: .color(Color(red: 1, green: 0.62, blue: 0.78)))
                }
                context.fill(Path(ellipseIn: CGRect(x: 162 - size * 0.7, y: top - size * 0.7, width: size * 1.4, height: size * 1.4)), with: .color(Color(red: 1, green: 0.85, blue: 0.35)))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct WearView: View {
    let wear: BuddyWear
    var body: some View {
        Canvas { context, size in
            let unit = size.width * 0.9 / 560
            context.translateBy(x: size.width * 0.4859, y: size.height * 0.59)
            context.scaleBy(x: unit, y: unit)
            switch wear {
            case .sunglasses:
                let ink = Color(red: 0.05, green: 0.05, blue: 0.08)
                var bridge = Path()
                bridge.move(to: CGPoint(x: -118, y: -42))
                bridge.addLine(to: CGPoint(x: 118, y: -42))
                context.stroke(bridge, with: .color(ink), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                for x in [-56.0, 56] {
                    context.fill(Path(roundedRect: CGRect(x: x - 47, y: -52, width: 94, height: 74), cornerRadius: 28), with: .color(ink))
                    var shine = Path()
                    shine.move(to: CGPoint(x: x - 24, y: -34))
                    shine.addLine(to: CGPoint(x: x - 4, y: -34))
                    context.stroke(shine, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                }
            case .chilly:
                for x in [-98.0, 98] { context.fill(Path(ellipseIn: CGRect(x: x - 24, y: 14, width: 48, height: 28)), with: .color(Color(red: 1, green: 0.42, blue: 0.5).opacity(0.7))) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Buddy with his face on. He blinks, breathes, and optionally winks, hops, and tilts when tapped or petted, unless Reduce Motion is on.
struct LivingBuddy: View {
    let picture: Image
    var mood: BuddyMood = .smile
    var isAlive = true
    var hasLightFace = false
    /// `nil` leaves the sprout the way it is in the picture.
    var growth: Int?
    var wear: BuddyWear?
    /// When true, tapping Buddy triggers a playful wink + hop and dragging gently tilts him in 3D.
    var interactive: Bool = false
    var onInteract: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isBlinking = false
    @State private var isWinking = false
    @State private var hopTrigger = 0
    @State private var dragTilt: CGSize = .zero

    private var displayedMood: BuddyMood {
        if isWinking && mood != .asleep { return .wink }
        return mood
    }

    var body: some View {
        let moves = isAlive && !reducesMotion
        let base = picture
            .resizable()
            .aspectRatio(336.0 / 576, contentMode: .fit)
            .overlay {
                BuddyFace(
                    mood: displayedMood,
                    ink: hasLightFace ? Color(white: 0.97) : Color(red: 0.04, green: 0.04, blue: 0.05),
                    glint: hasLightFace ? Color(white: 0.1) : .white,
                    isBlinking: isBlinking
                )
            }
            .overlay { if let wear, mood != .asleep { WearView(wear: wear) } }
            .overlay {
                if let growth, growth >= 2 {
                    GeometryReader { box in
                        BuddyCrown(stage: growth)
                            .frame(width: box.size.width, height: box.size.height * 0.42)
                            .offset(y: -box.size.height * 0.24)
                            .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
                            .id(growth)
                    }
                }
            }
            .scaleEffect(growth.map { [0.88, 0.94, 0.95, 0.91, 0.87][min(4, max(0, $0))] } ?? 1, anchor: .bottom)
            .phaseAnimator(moves ? [false, true] : [false]) { buddy, up in
                buddy
                    .rotationEffect(.degrees(up ? 1.6 : -0.6), anchor: .bottom)
                    .scaleEffect(x: 1, y: up ? 1.018 : 1, anchor: .bottom)
            } animation: { _ in .easeInOut(duration: mood == .asleep ? 2.6 : 1.7) }
            .offset(y: (hopTrigger.isMultiple(of: 2) || reducesMotion) ? 0 : -12)
            .scaleEffect(x: 1, y: (hopTrigger.isMultiple(of: 2) || reducesMotion) ? 1 : 1.06, anchor: .bottom)
            .animation(reducesMotion ? nil : .spring(response: 0.28, dampingFraction: 0.48), value: hopTrigger)
            #if os(iOS) || os(macOS)
            .rotation3DEffect(.degrees(reducesMotion ? 0 : Double(dragTilt.width) * 0.22), axis: (x: 0, y: 1, z: 0))
            .rotation3DEffect(.degrees(reducesMotion ? 0 : Double(-dragTilt.height) * 0.16), axis: (x: 1, y: 0, z: 0))
            #endif
            .task(id: moves) {
                guard moves else { isBlinking = false; return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(.random(in: 2.4...5.5)))
                    isBlinking = true
                    try? await Task.sleep(for: .milliseconds(130))
                    isBlinking = false
                }
            }
            .accessibilityHidden(true)

        #if os(iOS) || os(macOS)
        if interactive || onInteract != nil {
            base
                .contentShape(Rectangle())
                .onTapGesture {
                    triggerPlayfulWink()
                    onInteract?()
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            guard !reducesMotion else { return }
                            dragTilt = CGSize(
                                width: min(max(value.translation.width, -70), 70),
                                height: min(max(value.translation.height, -70), 70)
                            )
                        }
                        .onEnded { _ in
                            withAnimation(reducesMotion ? nil : .spring(response: 0.4, dampingFraction: 0.52)) {
                                dragTilt = .zero
                            }
                            triggerPlayfulWink()
                            onInteract?()
                        }
                )
        } else {
            base
        }
        #else
        base
        #endif
    }

    private func triggerPlayfulWink() {
        hopTrigger += 1
        Task { @MainActor in
            isWinking = true
            try? await Task.sleep(for: .milliseconds(550))
            isWinking = false
        }
    }
}

/// The places Buddy can be. Each one has its own colour.
enum BuddyPlace: String, CaseIterable, Sendable {
    case snow, rain, travel, car, money, slow, prayer, bill, birthday, night
    case plan, receipt, wallet, grow, talk

    var mood: BuddyMood {
        switch self {
        case .travel, .birthday, .grow, .talk: return .happy
        case .slow: return .worried
        case .night: return .asleep
        default: return .smile
        }
    }

    var tint: Color {
        switch self {
        case .snow, .rain: return Color(red: 0.66, green: 0.86, blue: 1)
        case .travel: return Color(red: 1, green: 0.79, blue: 0.24)
        case .car: return Color(red: 0.55, green: 0.94, blue: 0.69)
        case .money: return Color(red: 1, green: 0.62, blue: 0.25)
        case .slow: return Color(red: 0.66, green: 0.55, blue: 0.96)
        case .prayer: return Color(red: 1, green: 0.54, blue: 0.3)
        case .bill: return Color(red: 0.72, green: 0.6, blue: 1)
        case .birthday: return Color(red: 1, green: 0.56, blue: 0.7)
        case .night: return Color(red: 0.47, green: 0.47, blue: 1)
        case .plan: return Color(red: 0.66, green: 0.86, blue: 1)
        case .receipt: return Color(red: 1, green: 0.62, blue: 0.25)
        case .wallet: return Color(red: 0.47, green: 0.47, blue: 1)
        case .grow: return Color(red: 0.55, green: 0.94, blue: 0.69)
        case .talk: return Color(red: 1, green: 0.79, blue: 0.24)
        }
    }
}

/// One flat shape: a path in the drawing's own 390 x 440 space, or a circle.
private enum SceneShape {
    case path(String, Color)
    case line(String, Color, CGFloat)
    case circle(CGFloat, CGFloat, CGFloat, Color)

    func draw(in context: GraphicsContext) {
        switch self {
        case .path(let data, let color): context.fill(Path(drawing: data), with: .color(color))
        case .line(let data, let color, let width): context.stroke(Path(drawing: data), with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        case .circle(let x, let y, let r, let color): context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
        }
    }
}

extension Path {
    /// Reads the M, L, H, V, Q, C & Z commands of an SVG path. Only capital letters are used here.
    init(drawing data: String) {
        self.init()
        var numbers: [CGFloat] = [], command: Character = "M", text = "", point = CGPoint.zero
        func size(_ command: Character) -> Int { switch command { case "H", "V": 1; case "Q": 4; case "C": 6; default: 2 } }
        func flush(_ path: inout Path) {
            guard numbers.count == size(command) else { return }
            let n = numbers
            numbers = []
            switch command {
            case "M": point = CGPoint(x: n[0], y: n[1]); path.move(to: point); command = "L"
            case "L": point = CGPoint(x: n[0], y: n[1]); path.addLine(to: point)
            case "H": point.x = n[0]; path.addLine(to: point)
            case "V": point.y = n[0]; path.addLine(to: point)
            case "Q": point = CGPoint(x: n[2], y: n[3]); path.addQuadCurve(to: point, control: CGPoint(x: n[0], y: n[1]))
            case "C": point = CGPoint(x: n[4], y: n[5]); path.addCurve(to: point, control1: CGPoint(x: n[0], y: n[1]), control2: CGPoint(x: n[2], y: n[3]))
            default: break
            }
        }
        for character in data + " " {
            if character.isNumber || character == "." || character == "-" { text.append(character); continue }
            if let value = Double(text) { numbers.append(CGFloat(value)); flush(&self) }
            text = ""
            if character == "Z" { closeSubpath() } else if character.isLetter { command = character; numbers = [] }
        }
    }
}

/// Buddy inside his glowing circle, with whatever the moment needs around him.
struct BuddySceneView: View {
    let place: BuddyPlace
    let picture: Image
    var globe: Color
    /// The hill or road he stands on.
    var ground: Color
    /// What's behind everything, for things that need to stand out against it.
    var isDark = true
    var showsGlobe = true
    var hasLightFace = false
    var isAlive = true
    /// The page draws the blanket itself, so the scene leaves it out.
    var isTuckedIn = false
    /// How he feels right now, when it isn't what the place suggests.
    var mood: BuddyMood?
    var growth: Int?
    var wear: BuddyWear?
    /// Enables playful tap-wink & 3D tilt-on-drag interaction.
    var isInteractive = false
    var onInteract: (() -> Void)? = nil

    static let size = CGSize(width: 390, height: 440)

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / Self.size.width
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    if showsGlobe {
                        context.fill(Path(ellipseIn: globeFrame), with: .color(globe))
                        context.clip(to: Path(ellipseIn: globeFrame))
                    }
                    if place == .talk {
                        let colours: [Color] = [Color(red: 1, green: 0.36, blue: 0.56), BuddyPlace.money.tint, BuddyPlace.travel.tint, BuddyPlace.grow.tint]
                        for index in colours.indices {
                            let inset = CGFloat(index) * 34
                            context.fill(Path(ellipseIn: globeFrame.insetBy(dx: inset, dy: inset)), with: .color(colours[index]))
                        }
                    }
                    for shape in backdrop { shape.draw(in: context) }
                }
                .frame(width: Self.size.width, height: Self.size.height)
                Canvas { context, _ in
                    if hasRoad {
                        context.fill(Path(CGRect(x: -400, y: 420, width: 1_200, height: 40)), with: .color(ground))
                    } else {
                        context.fill(Path(ellipseIn: CGRect(x: -205, y: 410, width: 800, height: 500)), with: .color(ground))
                    }
                    for shape in behind { shape.draw(in: context) }
                }
                .frame(width: Self.size.width, height: Self.size.height)
                LivingBuddy(picture: picture, mood: mood ?? place.mood, isAlive: isAlive, hasLightFace: hasLightFace, growth: growth, wear: wear, interactive: isInteractive, onInteract: onInteract)
                    .frame(width: buddy.height * 336 / 576, height: buddy.height)
                    .rotationEffect(.degrees(place == .night ? -5 : 0))
                    .offset(x: buddy.x, y: buddy.y)
                Canvas { context, _ in
                    // The plants reach past the edges, so they're drawn a little smaller.
                    if place == .grow { context.translateBy(x: 15.6, y: 34); context.scaleBy(x: 0.92, y: 0.92) }
                    for shape in front { shape.draw(in: context) }
                }
                    .frame(width: Self.size.width, height: Self.size.height)
                    .allowsHitTesting(false)
            }
            .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
        }
        .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var hasRoad: Bool { place == .travel }
    private var globeFrame: CGRect { CGRect(x: 35, y: 52, width: 320, height: 320) }

    private var buddy: (x: CGFloat, y: CGFloat, height: CGFloat) {
        switch place {
        case .travel: return (98, 22, 330)
        case .snow, .rain: return (98, 104, 330)
        case .car, .bill, .plan, .receipt, .wallet: return (156, 60, 370)
        case .prayer: return (6, 236, 190)
        case .night: return (98, 66, 330)
        default: return (84, 56, 380)
        }
    }

    /// Clipped to the circle.
    private var backdrop: [SceneShape] {
        switch place {
        case .travel:
            return [.path("M0 460V190H50V140H100V220H140V160H190V110H240V200H280V150H330V210H390V460Z", .black.opacity(0.1))]
        case .prayer:
            let building = Color(red: 0.23, green: 0.08, blue: 0.31), window = Color(red: 1, green: 0.77, blue: 0.42), moon = Color(red: 1, green: 0.94, blue: 0.79)
            return [
                .path("M150 460V280H176C176 200 226 170 262 126C298 170 348 200 348 280H374V460Z", building),
                .path("M258 128V96H266V128Z", building),
                .path("M86 460V160L108 112L130 160V460Z", building), .path("M76 200H140V216H76Z", building),
                .path("M236 460V370Q236 334 262 316Q288 334 288 370V460Z", window),
                .circle(262, 80, 20, moon), .circle(271, 75, 17, globe)
            ]
        default: return []
        }
    }

    /// Between the hill & Buddy.
    private var behind: [SceneShape] {
        switch place {
        case .snow, .rain: return [.line("M200 60V410", isDark ? .white : Color(red: 0.04, green: 0.14, blue: 0.2), 10)]
        case .night: return [.path("M104 180H286Q338 180 338 232V360H52V232Q52 180 104 180Z", .white)]
        default: return []
        }
    }

    private var front: [SceneShape] {
        let grey = Color(red: 0.55, green: 0.55, blue: 0.6), night = Color(red: 0.05, green: 0.04, blue: 0.11)
        switch place {
        case .snow, .rain:
            let umbrella: [SceneShape] = [
                .line("M200 14V6", isDark ? .white : Color(red: 0.04, green: 0.14, blue: 0.2), 10),
                .path("M50 164C50 74 118 14 200 14C282 14 350 74 350 164Q325 140 300 164Q275 140 250 164Q225 140 200 164Q175 140 150 164Q125 140 100 164Q75 140 50 164Z", Color(red: 1, green: 0.36, blue: 0.56)),
                .path("M150 164Q152 68 200 15Q248 68 250 164Q225 140 200 164Q175 140 150 164Z", Color(red: 1, green: 0.56, blue: 0.7))
            ]
            let spots: [(CGFloat, CGFloat, CGFloat)] = [(30, 70, 7), (60, 190, 5), (24, 260, 8), (356, 60, 6), (366, 200, 8), (332, 310, 5), (48, 350, 6), (364, 360, 7)]
            let falling: [SceneShape] = spots.map { x, y, r in
                place == .snow ? .circle(x, y, r, .white) : .line("M\(Int(x)) \(Int(y))L\(Int(x) - 5) \(Int(y) + 20)", isDark ? BuddyPlace.rain.tint : .white, 5)
            }
            return falling + umbrella
        case .travel:
            let body = Color(red: 0.36, green: 0.36, blue: 1), low = Color(red: 0.25, green: 0.25, blue: 0.84)
            return [
                .line("M274 316L290 254", grey, 8),
                .path("M8 392Q4 318 62 314H324Q376 318 380 360V394Q380 410 362 410H24Q8 410 8 392Z", body),
                .path("M8 368H380V394Q380 410 362 410H24Q8 410 8 392Z", low),
                .circle(360, 350, 13, Color(red: 1, green: 0.96, blue: 0.79)),
                .circle(82, 410, 36, night), .circle(82, 410, 14, .white), .circle(308, 410, 36, night), .circle(308, 410, 14, .white)
            ]
        case .car:
            return [
                .path("M56 180H124Q146 180 146 202V430H34V202Q34 180 56 180Z", .white),
                .path("M64 202H116Q128 202 128 214V256Q128 268 116 268H64Q52 268 52 256V214Q52 202 64 202Z", Color(white: 0.11)),
                .line("M146 240H164Q176 240 176 254V350Q176 366 190 366", grey, 9),
                .path("M24 408H156V434H24Z", grey),
                .path("M90 296C72 320 66 332 66 344Q66 368 90 368Q114 368 114 344C114 332 108 320 90 296Z", BuddyPlace.money.tint)
            ]
        case .bill:
            return [
                .path("M34 176H152V432L132 416L113 432L93 416L73 432L54 416L34 432Z", .white),
                .line("M56 212H128M56 244H128M56 276H104", Color(white: 0.8), 10),
                .line("M66 338L86 360L122 316", Color(red: 0.18, green: 0.68, blue: 0.4), 14)
            ]
        case .plan:
            let dots: [SceneShape] = (0..<9).map { index in
                let x = CGFloat(66 + (index % 3) * 32), y = CGFloat(292 + (index / 3) * 34)
                return .circle(x, y, 9, index < 5 ? BuddyPlace.grow.tint : Color(white: 0.84))
            }
            let page: [SceneShape] = [
                .path("M46 212H150Q166 212 166 228V402Q166 418 150 418H46Q30 418 30 402V228Q30 212 46 212Z", .white),
                .path("M46 212H150Q166 212 166 228V258H30V228Q30 212 46 212Z", Color(red: 1, green: 0.36, blue: 0.56)),
                .line("M66 200V224M130 200V224", Color(white: 0.3), 9)
            ]
            return page + dots
        case .receipt:
            return [
                .path("M34 176H152V432L132 416L113 432L93 416L73 432L54 416L34 432Z", .white),
                .line("M56 212H128M56 244H128M56 276H128M56 308H96", Color(white: 0.8), 10),
                .line("M56 360H128", BuddyPlace.receipt.tint, 16)
            ]
        case .wallet:
            return [
                .path("M20 236L154 200Q168 197 172 210L190 278Q193 292 180 296L46 332Q32 335 28 322L10 254Q7 240 20 236Z", BuddyPlace.grow.tint),
                .path("M26 300H166Q182 300 182 316V398Q182 414 166 414H26Q10 414 10 398V316Q10 300 26 300Z", .white),
                .path("M10 324H182V346H10Z", Color(white: 0.16)), .path("M28 376H84V390H28Z", Color(white: 0.8))
            ]
        case .grow:
            let stem = Color(red: 0.18, green: 0.66, blue: 0.41), leaf = Color(red: 0.36, green: 0.82, blue: 0.55)
            return [
                .line("M44 430C44 380 40 350 46 300", stem, 10), .line("M346 430C346 390 350 370 344 336", stem, 10),
                .path("M45 360C12 358 -6 338 -10 310C22 306 44 326 45 360ZM46 330C78 328 98 306 100 276C66 274 46 296 46 330ZM46 304C28 290 26 266 36 246C56 260 58 286 46 304Z", leaf),
                .path("M346 400C314 398 296 380 292 354C322 350 344 370 346 400ZM346 372C376 370 396 350 398 324C366 322 346 342 346 372ZM344 340C330 326 328 306 338 288C354 302 356 324 344 340Z", leaf)
            ]
        case .night:
            if isTuckedIn { return [] }
            let quilt = isDark && ground != Color(red: 0.36, green: 0.36, blue: 1) ? Color(red: 0.2, green: 0.2, blue: 0.33) : ground
            return [.path("M34 322Q195 274 356 322V404Q356 432 328 432H62Q34 432 34 404Z", quilt), .path("M34 322Q195 274 356 322V368Q195 320 34 368Z", .white.opacity(0.16))]
        case .birthday:
            let colours = [BuddyPlace.travel.tint, BuddyPlace.car.tint, BuddyPlace.snow.tint, BuddyPlace.bill.tint]
            let spots: [(CGFloat, CGFloat)] = [(30, 60), (70, 130), (24, 220), (56, 320), (350, 70), (320, 150), (366, 230), (330, 330), (110, 30), (280, 26)]
            return spots.enumerated().map { .circle($1.0, $1.1, $0 % 2 == 0 ? 8 : 6, colours[$0 % colours.count]) }
        default: return []
        }
    }
}
