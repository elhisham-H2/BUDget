import SwiftUI
import WidgetKit

/// Cohesive cute Buddy illustrated frame used across Home Screen widgets:
/// `WidgetLook.sky` Obsidian base + glowing circular `WidgetLook.globe` orb + subtle `LivingBuddy` corner mascot + curved `WidgetLook.ground` dock.
struct BuddyHeroBackdrop: View {
    @Environment(\.widgetFamily) private var family

    let place: BuddyPlace
    var wear: BuddyWear? = nil
    var orbScale: CGFloat = 1.0
    var showBuddy: Bool = true
    var buddyOpacity: Double = 0.28
    var orbOpacity: Double = 0.24
    var showBottomGround: Bool = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let orbSize = (family == .systemLarge ? w * 0.72 : family == .systemMedium ? h * 1.02 : w * 0.88) * orbScale
            let buddyHeight = family == .systemLarge ? h * 0.30 : family == .systemMedium ? h * 0.56 : h * 0.44
            let buddyWidth = buddyHeight * 336.0 / 576.0

            ZStack(alignment: .topLeading) {
                WidgetLook.sky

                // Signature glowing circular Buddy backdrop orb
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                WidgetLook.globe(place).opacity(orbOpacity * 1.15),
                                place.tint.opacity(orbOpacity * 0.65),
                                WidgetLook.glow.opacity(orbOpacity * 0.25),
                                .clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: orbSize * 0.55
                        )
                    )
                    .frame(width: orbSize, height: orbSize)
                    .offset(
                        x: w - orbSize * 0.62,
                        y: family == .systemLarge ? -orbSize * 0.14 : h - orbSize * 0.74
                    )

                // Subtle ring halo around the glowing orb
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [WidgetLook.globe(place).opacity(0.28), place.tint.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
                    .frame(width: orbSize * 0.82, height: orbSize * 0.82)
                    .offset(
                        x: w - orbSize * 0.53,
                        y: family == .systemLarge ? -orbSize * 0.05 : h - orbSize * 0.65
                    )

                // Curved ground hill at the bottom edge matching the Buddy hero widget
                if showBottomGround {
                    let dockHeight: CGFloat = family == .systemSmall ? 26 : 34
                    Ellipse()
                        .fill(WidgetLook.ground.opacity(0.88))
                        .frame(width: w * 1.45, height: 140)
                        .offset(x: -w * 0.225, y: h - dockHeight)
                }

                // Peeking LivingBuddy + Bronze Cent Bud mascot duo
                if showBuddy {
                    LivingBuddy(
                        picture: SharedBuddy.picture,
                        mood: place.mood,
                        isAlive: false,
                        hasLightFace: SharedBuddy.hasLightFace,
                        growth: SharedBuddy.growth,
                        wear: wear
                    )
                    .frame(width: buddyWidth, height: buddyHeight)
                    .opacity(buddyOpacity)
                    .offset(
                        x: w - buddyWidth * 0.84,
                        y: h - buddyHeight * 0.86
                    )

                    let budSize = max(18, min(32, buddyWidth * 0.56))
                    WidgetBudBronzeCoin(size: budSize)
                        .opacity(min(1.0, buddyOpacity * 2.15))
                        .offset(
                            x: w - buddyWidth * 0.84 - budSize * 0.72,
                            y: h - budSize - (showBottomGround ? (family == .systemSmall ? 10 : 14) : 6)
                        )
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Crisp Bronze Cent (`¢`) coin badge for Bud sidekick on Home Screen widgets.
struct WidgetBudBronzeCoin: View {
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.94, green: 0.67, blue: 0.44),
                            Color(red: 0.76, green: 0.44, blue: 0.21),
                            Color(red: 0.44, green: 0.21, blue: 0.08)
                        ],
                        center: UnitPoint(x: 0.34, y: 0.30),
                        startRadius: 1,
                        endRadius: size * 0.58
                    )
                )
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color(red: 0.98, green: 0.80, blue: 0.60), Color(red: 0.40, green: 0.18, blue: 0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.2, size * 0.08)
                )
            Text("¢")
                .font(.system(size: size * 0.58, weight: .black, design: .rounded))
                .foregroundStyle(Color(red: 0.16, green: 0.07, blue: 0.02))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.32), radius: 2, y: 1)
    }
}

/// Small uppercase eyebrow label with SF Symbol icon matching Buddy's palette.
struct BuddyHeroEyebrow: View {
    let title: String
    let systemImage: String
    var tint: Color = WidgetLook.glow

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 10, weight: .black, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}

/// Signature glossy frosted pill for widget badges and interactive buttons.
struct BuddyHeroPill: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = .white
    var fill: Color = Color.white.opacity(0.14)

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(title)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(fill, in: .capsule)
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.75))
    }
}

/// Reusable frosted card surface inside medium and large widgets.
struct BuddyHeroCard<Content: View>: View {
    var cornerRadius: CGFloat = 14
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(9)
            .background(Color.white.opacity(0.08), in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
            )
    }
}
