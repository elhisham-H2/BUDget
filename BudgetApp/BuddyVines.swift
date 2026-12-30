import SwiftUI

// MARK: - Buddy & his vines

/// Three vines that grow around Buddy as the day goes, each with a leaf at the tip. A finished one gets a flower & gentle bloom glow.
struct BuddyVines: View {
    let parts: [(tint: Color, part: Double)]
    let picture: Image
    var hasLightFace = false
    var isAlive = true
    @State private var isOut = false
    @State private var bloomPulse = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// They start & end at the ground, so there's a gap at the bottom.
    private static let sweep = 0.8

    var body: some View {
        GeometryReader { box in
            let side = min(box.size.width, box.size.height)
            let thick = side * 0.068
            let done = parts.filter { $0.part >= 1 }.count
            ZStack {
                if done > 0 {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    (parts.first?.tint ?? .green).opacity(done == 3 ? 0.24 : 0.12),
                                    .clear
                                ],
                                center: .center,
                                startRadius: side * 0.12,
                                endRadius: side * 0.52
                            )
                        )
                        .scaleEffect(bloomPulse && !reducesMotion ? 1.06 : 0.96)
                        .animation(
                            reducesMotion ? nil : .easeInOut(duration: 2.2).repeatForever(autoreverses: true),
                            value: bloomPulse
                        )
                }

                ForEach(parts.indices, id: \.self) { index in
                    let ring = side - thick - CGFloat(index) * thick * 2.7
                    let target = min(1, max(0, parts[index].part))
                    let part = isOut || !isAlive ? target : 0
                    let isComplete = parts[index].part >= 1

                    ZStack {
                        Circle()
                            .trim(from: 0, to: Self.sweep)
                            .stroke(parts[index].tint.opacity(0.18), style: StrokeStyle(lineWidth: thick, lineCap: .round))
                        Circle()
                            .trim(from: 0, to: max(0.001, Self.sweep * part))
                            .stroke(parts[index].tint, style: StrokeStyle(lineWidth: thick, lineCap: .round))
                            .shadow(color: isComplete ? parts[index].tint.opacity(0.45) : .clear, radius: 6)

                        Image(systemName: isComplete ? "camera.macro" : "leaf.fill")
                            .font(.system(size: thick * 1.25, weight: .black))
                            .foregroundStyle(isComplete ? .white : parts[index].tint.mix(with: .black, by: 0.55))
                            .frame(width: thick * 1.5, height: thick * 1.5)
                            .background(parts[index].tint.mix(with: .white, by: 0.25), in: .circle)
                            .scaleEffect(isComplete && bloomPulse && !reducesMotion ? 1.12 : 1.0)
                            .rotationEffect(.degrees(-126 - 360 * Self.sweep * part))
                            .offset(x: ring / 2)
                            .rotationEffect(.degrees(360 * Self.sweep * part))
                    }
                    .frame(width: ring, height: ring)
                    .rotationEffect(.degrees(126))
                }

                LivingBuddy(
                    picture: picture,
                    mood: done == 3 ? .happy : .smile,
                    isAlive: isAlive,
                    hasLightFace: hasLightFace,
                    growth: done + 1
                )
                .frame(height: side * 0.44)
            }
            .frame(width: box.size.width, height: box.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .onAppear {
            withAnimation(reducesMotion ? nil : .spring(response: 1.1, dampingFraction: 0.8).delay(0.15)) {
                isOut = true
            }
            bloomPulse = true
        }
    }
}
