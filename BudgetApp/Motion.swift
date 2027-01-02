import SwiftUI

// All the movement in BUDget lives here, & all of it rests when Reduce Motion is on.

/// Buttons give a little under a finger, with optional tactile feedback and pointer hover lift.
struct H2Press: ButtonStyle {
    var firesHaptic: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let scale: CGFloat = configuration.isPressed && !reducesMotion
            ? 0.945
            : (isHovered && !reducesMotion ? 1.02 : 1)
        configuration.label
            .scaleEffect(scale)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reducesMotion ? nil : .spring(response: 0.24, dampingFraction: 0.56), value: configuration.isPressed)
            .animation(reducesMotion ? nil : .easeOut(duration: 0.16), value: isHovered)
            #if os(iOS) || os(macOS)
            .onHover { hovering in
                isHovered = hovering
            }
            #endif
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && firesHaptic {
                    H2Haptic.light(0.55)
                }
            }
    }
}
extension ButtonStyle where Self == H2Press {
    static var h2Press: H2Press { H2Press() }
    static var h2TactilePress: H2Press { H2Press(firesHaptic: true) }
}

/// The digits roll from zero to the real number the first time it's seen, then again whenever it changes.
struct RollingText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var shown: String?

    init(_ text: String) { self.text = text }
    static func start(_ text: String) -> String { String(text.map { $0.isNumber ? "0" : $0 }) }

    var body: some View {
        Text(shown ?? (reducesMotion ? text : Self.start(text)))
            .contentTransition(.numericText())
            .accessibilityLabel(text)
            .task(id: text) {
                guard shown != text else { return }
                if shown == nil, !reducesMotion { try? await Task.sleep(for: .milliseconds(180)) }
                withAnimation(reducesMotion ? nil : .spring(response: 0.75, dampingFraction: 0.82)) { shown = text }
            }
    }
}

/// Cards glide up into place, the top one first.
private struct Arrive: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isHere = false
    func body(content: Content) -> some View {
        content
            .opacity(isHere || reducesMotion ? 1 : 0)
            .offset(y: isHere || reducesMotion ? 0 : 26)
            .scaleEffect(isHere || reducesMotion ? 1 : 0.97)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { y in
                guard !isHere else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(min(0.32, max(0, y) / 2_600))) { isHere = true }
            }
            .onAppear {
                // In case the size never changes, like in a window that's already laid out.
                Task { try? await Task.sleep(for: .milliseconds(500)); if !isHere { isHere = true } }
            }
    }
}
extension View { func h2Arrive() -> some View { modifier(Arrive()) } }

/// Buddy's blanket: the panel with the money on it, pulled up to his chin. It rises & falls as he sleeps.
struct BlanketShape: Shape {
    var rise: CGFloat
    /// How much of the fold at the top to draw. `nil` is the whole blanket.
    var fold: CGFloat?
    var animatableData: CGFloat { get { rise } set { rise = newValue } }

    func path(in rect: CGRect) -> Path {
        let edge = rect.minY - rise * 0.8, middle = rect.minY - rise * 1.2
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: edge))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: edge), control: CGPoint(x: rect.midX, y: middle))
            if let fold {
                path.addLine(to: CGPoint(x: rect.maxX, y: edge + fold))
                path.addQuadCurve(to: CGPoint(x: rect.minX, y: edge + fold), control: CGPoint(x: rect.midX, y: middle + fold))
            } else {
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            }
            path.closeSubpath()
        }
    }
}

struct Blanket: View {
    let color: Color
    let rise: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Color.clear.phaseAnimator(reducesMotion ? [false] : [false, true]) { _, up in
            let height = rise * (up ? 1.05 : 1)
            ZStack {
                BlanketShape(rise: height).fill(color)
                BlanketShape(rise: height, fold: min(38, rise * 0.36)).fill(.white.opacity(0.16))
            }
        } animation: { _ in .easeInOut(duration: 2.6) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What's in the air around Buddy: live weather atmosphere, stars, confetti, leaves or subtle sparkles.
struct AirAround: View {
    let place: BuddyPlace
    let ink: Color
    var isOn: Bool
    var atmosphere: WeatherAtmosphere? = nil
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if isOn, !reducesMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: scenePhase != .active)) { time in
                Canvas { context, size in draw(context, size, time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)) }
            }
            // Nothing drifts over the words at the top.
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black, location: 0.44)], startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Always the same number for the same seed, so nothing jumps between frames.
    private func random(_ seed: Int) -> Double { let x = sin(Double(seed) * 127.1 + 11.7) * 43_758.5453; return x - x.rounded(.down) }

    private func draw(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        func fall(_ count: Int, _ speed: Double, _ sway: Double, _ each: (Int, CGPoint, Double) -> Void) {
            for index in 0..<count {
                let pace = speed * (0.6 + random(index) * 0.8), way = (random(index + 50) + time * pace).truncatingRemainder(dividingBy: 1)
                each(index, CGPoint(x: random(index + 99) * size.width + sin(time * 0.9 + Double(index)) * sway, y: way * size.height), sin(way * .pi))
            }
        }
        func twinkle(_ count: Int, _ color: Color, below: Double = 0.75) {
            for index in 0..<count {
                let glow = 0.5 + 0.5 * sin(time * (0.8 + random(index) * 1.4) + Double(index) * 2), radius = 1.2 + random(index + 7) * 2
                let spot = CGPoint(x: random(index + 21) * size.width, y: random(index + 43) * size.height * below)
                var star = Path()
                star.addEllipse(in: CGRect(x: spot.x - radius, y: spot.y - radius, width: radius * 2, height: radius * 2))
                if index % 3 == 0 {
                    star.addRoundedRect(in: CGRect(x: spot.x - radius * 3, y: spot.y - 0.5, width: radius * 6, height: 1), cornerSize: CGSize(width: 1, height: 1))
                    star.addRoundedRect(in: CGRect(x: spot.x - 0.5, y: spot.y - radius * 3, width: 1, height: radius * 6), cornerSize: CGSize(width: 1, height: 1))
                }
                context.fill(star, with: .color(color.opacity(0.15 + glow * 0.6)))
            }
        }

        if let atmosphere {
            switch atmosphere {
            case .snow:
                fall(36, 0.11, 13) { index, spot, light in
                    let radius = 1.8 + random(index + 5) * 3.1
                    context.fill(Path(ellipseIn: CGRect(x: spot.x, y: spot.y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.86 * light)))
                }
                return
            case .hailSleet:
                fall(34, 0.68, 4) { index, spot, light in
                    if index % 2 == 0 {
                        var streak = context
                        streak.translateBy(x: spot.x, y: spot.y)
                        streak.rotate(by: .degrees(14))
                        streak.fill(Path(roundedRect: CGRect(x: -1, y: -7, width: 2.2, height: 13), cornerRadius: 1.1), with: .color(Color.cyan.opacity(0.68 * light)))
                    } else {
                        let d = 3.2 + random(index) * 2.2
                        context.fill(Path(ellipseIn: CGRect(x: spot.x, y: spot.y, width: d, height: d)), with: .color(.white.opacity(0.82 * light)))
                    }
                }
                return
            case .thunder:
                let flashPhase = sin(time * 1.9) * sin(time * 4.7)
                if flashPhase > 0.88 {
                    let alpha = (flashPhase - 0.88) * 1.8
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.85, green: 0.92, blue: 1.0).opacity(min(0.24, alpha))))
                }
                fall(36, 1.05, 3) { index, spot, light in
                    var drop = context
                    drop.translateBy(x: spot.x, y: spot.y)
                    drop.rotate(by: .degrees(10))
                    drop.fill(Path(roundedRect: CGRect(x: -1.1, y: -9, width: 2.3, height: 18 + random(index) * 10), cornerRadius: 1.2), with: .color(BuddyPlace.rain.tint.opacity(0.75 * light)))
                }
                return
            case .rain:
                fall(32, 0.9, 1.5) { index, spot, light in
                    var drop = context
                    drop.translateBy(x: spot.x, y: spot.y)
                    drop.rotate(by: .degrees(7))
                    drop.fill(Path(roundedRect: CGRect(x: -1.1, y: -8, width: 2.3, height: 16 + random(index) * 12), cornerRadius: 1.2), with: .color(BuddyPlace.rain.tint.opacity(0.72 * light)))
                }
                return
            case .fog:
                for band in 0..<5 {
                    let w = size.width * (0.68 + random(band) * 0.45)
                    let h = 38.0 + random(band + 11) * 24.0
                    let drift = (random(band + 30) + time * (0.025 + Double(band) * 0.008)).truncatingRemainder(dividingBy: 1.4) - 0.2
                    let rect = CGRect(x: drift * size.width - w * 0.2, y: size.height * (0.44 + Double(band) * 0.09), width: w, height: h)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.11)))
                }
                return
            case .cloudy:
                for idx in 0..<4 {
                    let w = size.width * (0.46 + random(idx + 3) * 0.28)
                    let h = 28.0 + random(idx + 9) * 18.0
                    let drift = (random(idx + 17) + time * (0.018 + Double(idx) * 0.005)).truncatingRemainder(dividingBy: 1.5) - 0.25
                    let y = size.height * (0.38 + Double(idx) * 0.08)
                    let rect = CGRect(x: drift * size.width, y: y, width: w, height: h)
                    context.fill(Path(roundedRect: rect, cornerRadius: h * 0.5), with: .color(ink.opacity(0.08)))
                }
                return
            case .freezingFrost:
                // Stationary twinkling hexagonal ice crystals for dry sub-zero air (distinct from falling snow).
                for index in 0..<16 {
                    let glow = 0.4 + 0.6 * sin(time * (0.9 + random(index) * 1.1) + Double(index) * 1.7)
                    let spot = CGPoint(x: random(index + 19) * size.width, y: size.height * (0.36 + random(index + 41) * 0.52))
                    let r = 3.2 + random(index + 7) * 3.0
                    var crystal = context
                    crystal.translateBy(x: spot.x, y: spot.y)
                    crystal.rotate(by: .radians(time * 0.12 + Double(index)))
                    for spoke in 0..<3 {
                        var line = crystal
                        line.rotate(by: .degrees(Double(spoke) * 60))
                        line.fill(Path(roundedRect: CGRect(x: -r, y: -0.6, width: r * 2, height: 1.2), cornerRadius: 0.6), with: .color(Color(red: 0.78, green: 0.93, blue: 1.0).opacity(0.18 + glow * 0.48)))
                    }
                }
                return
            case .clearDay:
                let pulse = 0.5 + 0.5 * sin(time * 0.7)
                let sunCenter = CGPoint(x: size.width * 0.84, y: size.height * 0.42)
                for ray in 0..<3 {
                    let radius = 48.0 + Double(ray) * 34.0 + pulse * 10.0
                    context.fill(
                        Path(ellipseIn: CGRect(x: sunCenter.x - radius, y: sunCenter.y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(Color(red: 1.0, green: 0.86, blue: 0.42).opacity(0.08 - Double(ray) * 0.02))
                    )
                }
                twinkle(10, Color(red: 1.0, green: 0.92, blue: 0.62), below: 0.85)
                return
            case .clearNight:
                twinkle(22, Color(red: 0.92, green: 0.95, blue: 1.0), below: 0.82)
                return
            }
        }

        switch place {
        case .snow:
            fall(34, 0.11, 12) { index, spot, light in
                let radius = 1.8 + random(index + 5) * 3
                context.fill(Path(ellipseIn: CGRect(x: spot.x, y: spot.y, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.85 * light)))
            }
        case .rain:
            fall(30, 0.9, 0) { index, spot, light in
                context.fill(Path(roundedRect: CGRect(x: spot.x, y: spot.y, width: 2.4, height: 16 + random(index) * 12), cornerRadius: 1.2), with: .color(place.tint.opacity(0.7 * light)))
            }
        case .birthday:
            let colours = [BuddyPlace.travel.tint, BuddyPlace.car.tint, BuddyPlace.snow.tint, BuddyPlace.bill.tint]
            fall(30, 0.16, 16) { index, spot, light in
                var paper = context
                paper.translateBy(x: spot.x, y: spot.y)
                paper.rotate(by: .radians(time * (1 + random(index)) + Double(index)))
                paper.fill(Path(roundedRect: CGRect(x: -4, y: -2.5, width: 9, height: 5), cornerRadius: 1.5), with: .color(colours[index % colours.count].opacity(light)))
            }
        case .grow:
            fall(12, 0.07, 14) { index, spot, light in
                var leaf = context
                leaf.translateBy(x: spot.x, y: size.height - spot.y)
                leaf.rotate(by: .radians(sin(time + Double(index)) * 0.8))
                var shape = Path()
                shape.move(to: CGPoint(x: 0, y: 7))
                shape.addQuadCurve(to: CGPoint(x: 0, y: -7), control: CGPoint(x: 8, y: 0))
                shape.addQuadCurve(to: CGPoint(x: 0, y: 7), control: CGPoint(x: -8, y: 0))
                leaf.fill(shape, with: .color(place.tint.opacity(0.7 * light)))
            }
        case .night:
            twinkle(22, .white)
            for index in 0..<3 {
                let way = (time * 0.22 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                let spot = CGPoint(x: size.width * 0.66 + way * 52 + sin(way * 7) * 7, y: size.height * (0.66 - way * 0.26))
                context.draw(Text("z").font(.system(size: 18 + way * 26, weight: .heavy, design: .rounded)).foregroundStyle(ink.opacity(sin(way * .pi) * 0.9)), at: spot)
            }
        case .prayer: twinkle(18, Color(red: 1, green: 0.94, blue: 0.79), below: 0.8)
        case .money, .wallet, .talk, .plan, .receipt: twinkle(9, place.tint, below: 0.9)
        case .car, .travel, .bill, .slow: break
        }
    }
}

// MARK: - App-Wide Micro-Animations

/// Soft rhythmic glow pulse that rests cleanly when Reduce Motion is enabled.
private struct H2BreathGlowModifier: ViewModifier {
    var isActive: Bool
    var color: Color
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func body(content: Content) -> some View {
        content.phaseAnimator((isActive && !reducesMotion) ? [false, true] : [false]) { view, pulsing in
            view.shadow(color: color.opacity(pulsing ? 0.36 : 0.12), radius: pulsing ? 12 : 4, y: 2)
        } animation: { _ in
            .easeInOut(duration: 1.8)
        }
    }
}

/// Gentle floating bobbing motion for featured mascots and badges.
private struct H2FloatingModifier: ViewModifier {
    var enabled: Bool
    var distance: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func body(content: Content) -> some View {
        content.phaseAnimator((enabled && !reducesMotion) ? [false, true] : [false]) { view, up in
            view.offset(y: up ? -distance : distance * 0.4)
        } animation: { _ in
            .easeInOut(duration: 2.1)
        }
    }
}

/// Pointer hover elevation & accent rim highlight on iPadOS trackpad and macOS windows.
private struct H2HoverLiftModifier: ViewModifier {
    var cornerRadius: CGFloat
    var accent: Color?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovered && !reducesMotion ? 1.012 : 1)
            .overlay {
                if let accent, isHovered {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(accent.opacity(0.45), lineWidth: 1.2)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: (accent ?? .black).opacity(isHovered ? 0.22 : 0), radius: isHovered ? 10 : 0, y: 4)
            .animation(reducesMotion ? nil : .spring(response: 0.24, dampingFraction: 0.72), value: isHovered)
            #if os(iOS) || os(macOS)
            .onHover { hovering in
                isHovered = hovering
            }
            #endif
    }
}

/// Celebration particle burst (coins, sparkles, hearts) triggered on pet/high-five/win interactions.
struct H2ReactionParticles: View {
    var trigger: Int
    var tint: Color = Color(red: 0.98, green: 0.78, blue: 0.24)
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isOut = false

    var body: some View {
        ZStack {
            ForEach(0..<10, id: \.self) { index in
                let angle = Double(index) / 10.0 * 2.0 * .pi
                let radius: CGFloat = index.isMultiple(of: 2) ? 62 : 44
                let symbol = index % 4 == 0 ? "heart.fill"
                    : index % 4 == 1 ? "dollarsign.circle.fill"
                    : index % 4 == 2 ? "centsign.circle.fill" : "sparkle"
                Image(systemName: symbol)
                    .font(.system(size: index.isMultiple(of: 3) ? 15 : 11, weight: .bold))
                    .foregroundStyle([tint, .pink, .mint, .yellow][index % 4])
                    .scaleEffect(isOut ? 0.75 : 0.2)
                    .rotationEffect(.degrees(isOut ? 140 : -20))
                    .offset(x: isOut ? cos(angle) * radius : 0, y: isOut ? sin(angle) * radius - 14 : 0)
                    .opacity(isOut ? 0 : 0.96)
            }
        }
        .onChange(of: trigger) { _, _ in
            guard !reducesMotion else { return }
            isOut = false
            withAnimation(.easeOut(duration: 0.92)) {
                isOut = true
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func h2BreathGlow(isActive: Bool = true, color: Color = .purple) -> some View {
        modifier(H2BreathGlowModifier(isActive: isActive, color: color))
    }

    func h2Floating(enabled: Bool = true, distance: CGFloat = 3.5) -> some View {
        modifier(H2FloatingModifier(enabled: enabled, distance: distance))
    }

    func h2HoverLift(cornerRadius: CGFloat = 22, accent: Color? = nil) -> some View {
        modifier(H2HoverLiftModifier(cornerRadius: cornerRadius, accent: accent))
    }
}
