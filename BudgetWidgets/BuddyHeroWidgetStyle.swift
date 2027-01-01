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
    var lightCapable: Bool = false

    private var studio: WidgetStudioConfig { WidgetStudioConfig.load() }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let orbSize = (family == .systemLarge ? w * 0.72 : family == .systemMedium ? h * 1.02 : w * 0.88) * orbScale
            let buddyHeight = family == .systemLarge ? h * 0.30 : family == .systemMedium ? h * 0.56 : h * 0.44
            let buddyWidth = buddyHeight * 336.0 / 576.0
            let effectiveOrbOpacity = (studio.showBorderGlow && studio.surfaceTheme != .pureOLED) ? orbOpacity : 0
            let useLightSurface = lightCapable && WidgetLook.isLightThemeConfigured

            ZStack(alignment: .topLeading) {
                if lightCapable {
                    WidgetLook.lightCapableSky()
                } else {
                    WidgetLook.sky
                }

                // Signature glowing circular Buddy backdrop orb
                if effectiveOrbOpacity > 0 {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    WidgetLook.globe(place).opacity(effectiveOrbOpacity * (useLightSurface ? 0.55 : 1.15)),
                                    place.tint.opacity(effectiveOrbOpacity * (useLightSurface ? 0.28 : 0.65)),
                                    WidgetLook.glow.opacity(effectiveOrbOpacity * 0.20),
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
                                colors: [WidgetLook.globe(place).opacity(useLightSurface ? 0.18 : 0.28), place.tint.opacity(0.08)],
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
                }

                // Curved ground hill at the bottom edge matching the Buddy hero widget
                if showBottomGround && !useLightSurface && studio.surfaceTheme != .pureOLED {
                    let dockHeight: CGFloat = family == .systemSmall ? 26 : 34
                    Ellipse()
                        .fill(WidgetLook.ground.opacity(0.88))
                        .frame(width: w * 1.45, height: 140)
                        .offset(x: -w * 0.225, y: h - dockHeight)
                }

                // Peeking LivingBuddy + Bronze Cent Bud mascot duo
                if showBuddy && studio.showMascots {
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

/// Sculpted 3D Clay Cent (`¢`) mascot badge for Bud sidekick on Home Screen widgets, honoring synced `BudCoinStyle` & Buddy's outfit.
struct WidgetBudBronzeCoin: View {
    var size: CGFloat = 24
    var styleRaw: String? = nil
    var outfitRaw: String? = nil

    var body: some View {
        let hexes = BudgetSharedBridge.budPaletteHexes(styleRaw: styleRaw, outfitRaw: outfitRaw)
        let topCol = Color(hexString: hexes.top) ?? Color(red: 0.96, green: 0.78, blue: 0.62)
        let midCol = Color(hexString: hexes.mid) ?? Color(red: 0.78, green: 0.52, blue: 0.31)
        let deepCol = Color(hexString: hexes.deep) ?? Color(red: 0.42, green: 0.21, blue: 0.08)
        let ink = hexes.darkInk ? Color(red: 0.09, green: 0.06, blue: 0.05) : Color.white

        Canvas { context, sz in
            let s = min(sz.width, sz.height)
            let cx = sz.width * 0.5
            let cy = sz.height * 0.56
            let u = s / 64.0

            // Twin almond sprout leaves on top
            for (angle, dx): (Double, CGFloat) in [(-24.0, -3.5), (22.0, 3.5)] {
                var ctx = context
                ctx.translateBy(x: cx + dx * u, y: cy - 24 * u)
                ctx.rotate(by: .degrees(angle))
                var leaf = Path()
                leaf.move(to: .zero)
                leaf.addQuadCurve(to: CGPoint(x: 0, y: -12 * u), control: CGPoint(x: -5.5 * u, y: -6 * u))
                leaf.addQuadCurve(to: .zero, control: CGPoint(x: 5.5 * u, y: -6 * u))
                ctx.fill(
                    leaf,
                    with: .linearGradient(
                        Gradient(colors: [Color(red: 0.45, green: 0.88, blue: 0.56), Color(red: 0.16, green: 0.58, blue: 0.32)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: -12 * u)
                    )
                )
            }

            // Sculpted clay coin base + rim bounce highlight
            let coinRect = CGRect(x: cx - 22 * u, y: cy - 22 * u, width: 44 * u, height: 44 * u)
            context.fill(
                Path(ellipseIn: coinRect),
                with: .radialGradient(
                    Gradient(colors: [topCol, midCol, deepCol]),
                    center: CGPoint(x: cx - 7 * u, y: cy - 8 * u),
                    startRadius: 1,
                    endRadius: 28 * u
                )
            )
            context.stroke(
                Path(ellipseIn: coinRect.insetBy(dx: 1.5 * u, dy: 1.5 * u)),
                with: .linearGradient(
                    Gradient(colors: [topCol.opacity(0.95), deepCol]),
                    startPoint: CGPoint(x: coinRect.minX, y: coinRect.minY),
                    endPoint: CGPoint(x: coinRect.maxX, y: coinRect.maxY)
                ),
                lineWidth: max(1.0, 2.2 * u)
            )

            // Raised central ¢ stem caps peeking top & bottom
            let stemW = 7.5 * u
            let stemTop = Path(roundedRect: CGRect(x: cx - stemW * 0.5, y: cy - 25 * u, width: stemW, height: 9 * u), cornerRadius: stemW * 0.5)
            let stemBot = Path(roundedRect: CGRect(x: cx - stemW * 0.5, y: cy + 16 * u, width: stemW, height: 9 * u), cornerRadius: stemW * 0.5)
            for cap in [stemTop, stemBot] {
                context.fill(
                    cap,
                    with: .linearGradient(
                        Gradient(colors: [topCol, midCol, deepCol]),
                        startPoint: CGPoint(x: cx, y: cy - 25 * u),
                        endPoint: CGPoint(x: cx, y: cy + 25 * u)
                    )
                )
            }

            // Glossy spec highlight
            context.fill(
                Path(ellipseIn: CGRect(x: cx - 13 * u, y: cy - 16 * u, width: 12 * u, height: 6 * u)),
                with: .color(Color.white.opacity(0.32))
            )

            // Expressive pill eyes + glints + smile
            for eyeX in [cx - 6.0 * u, cx + 6.0 * u] {
                let eyeRect = CGRect(x: eyeX - 2.2 * u, y: cy - 6.0 * u, width: 4.4 * u, height: 6.4 * u)
                context.fill(Path(roundedRect: eyeRect, cornerRadius: 2.2 * u), with: .color(ink))
                context.fill(Path(ellipseIn: CGRect(x: eyeX - 0.5 * u, y: cy - 4.8 * u, width: 1.8 * u, height: 1.8 * u)), with: .color(.white))
            }
            var smile = Path()
            smile.move(to: CGPoint(x: cx - 5.5 * u, y: cy + 5.5 * u))
            smile.addQuadCurve(to: CGPoint(x: cx + 5.5 * u, y: cy + 5.5 * u), control: CGPoint(x: cx, y: cy + 10.5 * u))
            context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: max(1.2, 2.2 * u), lineCap: .round))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1.5)
    }
}

/// Reusable customized mini card/pass surface for widgets with dual gradient + finish sheen + watermark icon/emoji.
struct WidgetMiniCardSurface<Content: View>: View {
    var startHex: String
    var endHex: String
    var finishRaw: String? = nil
    var customEmoji: String? = nil
    var customIcon: String? = nil
    var textColorHex: String? = nil
    var cornerRadius: CGFloat = 14
    @ViewBuilder let content: () -> Content

    private var startCol: Color { Color(hexString: startHex) ?? Color(hexString: "7C3AED") ?? .purple }
    private var endCol: Color { Color(hexString: endHex) ?? Color(hexString: "1E0B38") ?? .black }
    private var ink: Color { Color(hexString: textColorHex ?? "") ?? .white }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: [startCol, endCol], startPoint: .topLeading, endPoint: .bottomTrailing)

            finishOverlay

            if let customEmoji, !customEmoji.isEmpty {
                Text(customEmoji)
                    .font(.system(size: 30))
                    .opacity(0.24)
                    .padding(6)
            } else if let customIcon, !customIcon.isEmpty {
                Image(systemName: customIcon)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(ink.opacity(0.18))
                    .padding(8)
            }

            content()
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(finishRaw == "Minimal" ? 0.28 : 0.16), lineWidth: 0.9)
        )
    }

    @ViewBuilder
    private var finishOverlay: some View {
        switch finishRaw {
        case "Holographic":
            LinearGradient(
                colors: [Color.cyan.opacity(0.32), Color.pink.opacity(0.26), Color.yellow.opacity(0.20), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case "Aurora Mesh":
            RadialGradient(
                colors: [Color.white.opacity(0.26), startCol.opacity(0.18), .clear],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 90
            )
        case "Brushed Metal":
            LinearGradient(
                colors: [.white.opacity(0.18), .clear, .white.opacity(0.12), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        case "Carbon":
            Color.black.opacity(0.22)
        case "Matte":
            Color.black.opacity(0.08)
        default:
            // Gloss & Minimal subtle sheen
            LinearGradient(
                colors: [.white.opacity(0.22), .clear],
                startPoint: .topLeading,
                endPoint: .center
            )
        }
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
    var lightCapable: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(9)
            .background(WidgetLook.cardFill(lightCapable: lightCapable), in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(WidgetLook.cardStroke(lightCapable: lightCapable), lineWidth: 0.75)
            )
    }
}
