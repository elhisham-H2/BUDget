import SwiftUI

/// The parts of Home the tour points at. Each one reports where it is on the screen.
enum GuideTarget: Hashable { case settings, balance, logEntry, buddy, tools }

@MainActor @Observable
final class GuideFrames {
    static let shared = GuideFrames()
    var frames: [GuideTarget: CGRect] = [:]
}

extension View {
    func guideTarget(_ target: GuideTarget) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { GuideFrames.shared.frames[target] = $0 }
    }
}

/// A tour for new people. It dims the app & lights up the button it's talking about.
struct WelcomeGuide: View {
    static let pendingKey = "h2_guide_pending_v1"

    private enum Spot { case none, target(GuideTarget), tab(Int) }

    private struct Step {
        let icon: String
        let title: String
        let text: String
        var spot = Spot.none
    }

    private static let steps = [
        Step(icon: "hand.wave.fill", title: "Welcome to BUDget", text: "Let me show you around. It takes about a minute, and nothing here moves real money."),
        Step(icon: "gauge.with.dots.needle.50percent", title: "Your money at a glance", text: "Safe today is what you can spend today and still make it to the end of the month.", spot: .target(.balance)),
        Step(icon: "plus.circle.fill", title: "Log what you spend", text: "Tap here and type it the way you'd say it, like \"Lunch 12.50\". You can scan a receipt too.", spot: .target(.logEntry)),
        Step(icon: "sparkles", title: "Too busy? Ask Buddy", text: "Tell Buddy everything at once: \"Gas 40, lunch 12, got paid 500\". It adds it all after you say OK.", spot: .target(.buddy)),
        Step(icon: "wrench.and.screwdriver.fill", title: "Your toolbox", text: "Swipe through for receipts, taxes, places nearby, payday, trips and more.", spot: .target(.tools)),
        Step(icon: "calendar.badge.checkmark", title: "Start with your plan", text: "Add your income and bills here first. Everything else builds on it.", spot: .tab(1)),
        Step(icon: "wallet.bifold.fill", title: "Cards & Apple Pay", text: "Add your cards here and let Apple Pay purchases log themselves.", spot: .tab(3)),
        Step(icon: "leaf.fill", title: "Save & invest", text: "Goals, savings and investing live here.", spot: .tab(4)),
        Step(icon: "gearshape.fill", title: "Make it yours", text: "Tap the logo for a Face ID or PIN lock, reminders and Tips & How-To.", spot: .target(.settings)),
        Step(icon: "checkmark.seal.fill", title: "You're all set", text: "Want to add your income now? You can see this tour again from Settings.")
    ]

    @EnvironmentObject private var store: AppDataStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isFocused: Bool
    @Binding var selectedTab: Int
    var onFinish: () -> Void
    @State private var index = 0
    @State private var isPulsing = false

    private var step: Step { Self.steps[index] }
    private var isLast: Bool { index == Self.steps.count - 1 }

    var body: some View {
        GeometryReader { screen in
            let hole = hole(in: screen.size)
            ZStack {
                Dimmed(hole: hole ?? CGRect(x: screen.size.width / 2, y: screen.size.height / 2, width: 0, height: 0))
                    .fill(Color.black.opacity(0.78), style: FillStyle(eoFill: true))
                    .contentShape(Rectangle())
                    .onTapGesture { if !isLast { move(1) } }
                    .accessibilityHidden(true)
                if let hole {
                    ring(hole).stroke(store.activeAccent.highlight, lineWidth: 3)
                    ring(hole.insetBy(dx: -6, dy: -6))
                        .stroke(store.activeAccent.highlight.opacity(isPulsing ? 0 : 0.7), lineWidth: 3)
                        .scaleEffect(isPulsing ? 1.12 : 1, anchor: UnitPoint(x: hole.midX / screen.size.width, y: hole.midY / screen.size.height))
                        .animation(reduceMotion ? nil : .easeOut(duration: 1.2).repeatForever(autoreverses: false), value: isPulsing)
                }
                bubble
                    .frame(maxWidth: 380)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(hole, screen.size))
                    .padding(padding(hole, screen))
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
        .onAppear { isPulsing = true; isFocused = true }
    }

    private func ring(_ rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: min(24, rect.height / 2), style: .continuous) }

    private func hole(in size: CGSize) -> CGRect? {
        switch step.spot {
        case .none: return nil
        case .target(let target):
            guard let frame = GuideFrames.shared.frames[target], frame.height > 0, frame.minY >= 0, frame.maxY < size.height - 40 else { return nil }
            return frame.insetBy(dx: -6, dy: -6).intersection(CGRect(x: 4, y: 0, width: size.width - 8, height: size.height))
        case .tab(let tab):
            // iPads show the tabs at the top, in different places.
            guard sizeClass == .compact, size.height > size.width else { return nil }
            let place = store.activeLayoutDirection == .rightToLeft ? 4 - tab : tab
            let x = size.width * (0.155 + 0.1715 * CGFloat(place))
            return CGRect(x: x - 34, y: size.height - 80, width: 68, height: 56)
        }
    }

    private func isAbove(_ hole: CGRect, _ size: CGSize) -> Bool { hole.midY > size.height / 2 }

    private func alignment(_ hole: CGRect?, _ size: CGSize) -> Alignment {
        guard let hole else { return .center }
        return isAbove(hole, size) ? .bottom : .top
    }

    private func padding(_ hole: CGRect?, _ screen: GeometryProxy) -> EdgeInsets {
        guard let hole else { return EdgeInsets() }
        return isAbove(hole, screen.size)
            ? EdgeInsets(top: 0, leading: 0, bottom: screen.size.height - hole.minY + 18, trailing: 0)
            : EdgeInsets(top: hole.maxY + 18, leading: 0, bottom: 0, trailing: 0)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: step.icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(store.activeAccent.primary, in: .circle)
                    .accessibilityHidden(true)
                Text(store.l(step.title)).font(.system(.title3, design: .rounded, weight: .heavy)).accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isFocused)
            }
            Text(store.l(step.text)).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 5) {
                ForEach(Self.steps.indices, id: \.self) { step in
                    Capsule().fill(step == index ? store.activeAccent.highlight : Color.secondary.opacity(0.35)).frame(width: step == index ? 16 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(index + 1) / \(Self.steps.count)")
            HStack {
                Button(store.l(isLast ? "Later" : "Skip")) { onFinish() }.foregroundStyle(.secondary)
                Spacer()
                if index > 0, !isLast { Button(store.l("Back")) { move(-1) }.buttonStyle(.bordered) }
                Button(store.l(isLast ? "Open Plan" : "Next")) {
                    if isLast { selectedTab = 1; onFinish() } else { move(1) }
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
            .font(.subheadline.bold())
        }
        .foregroundStyle(H2Theme.primaryText)
        .padding(18)
        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(store.activeAccent.highlight.opacity(0.4)))
        .shadow(color: store.activeAccent.primary.opacity(0.4), radius: 24)
    }

    private func move(_ by: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) { index = min(max(index + by, 0), Self.steps.count - 1) }
        isFocused = true
    }
}

/// The whole screen with a rounded hole. The hole glides from one button to the next.
private struct Dimmed: Shape {
    var hole: CGRect
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(hole.origin.x, hole.origin.y), AnimatablePair(hole.width, hole.height)) }
        set { hole = CGRect(x: newValue.first.first, y: newValue.first.second, width: newValue.second.first, height: newValue.second.second) }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if hole.width > 0, hole.height > 0 { path.addRoundedRect(in: hole, cornerSize: CGSize(width: min(24, hole.height / 2), height: min(24, hole.height / 2)), style: .continuous) }
        return path
    }
}
