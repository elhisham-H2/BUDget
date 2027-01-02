import SwiftUI

extension H2ThemeAccent {
    /// Links, switches & buttons that don't pick a colour of their own.
    var controls: Color { self == .plainBlack ? Color(white: 0.62) : self == .plainWhite ? Color(white: 0.34) : inkHighlight }
    /// The solid colour behind the big number at the top of every page. White words always sit on it.
    var heroColor: Color { self == .blackPurple ? Color(white: 0.05) : isPlain ? Color(white: 0.13) : Color.black.mix(with: deepTint, by: 0.82, in: .device) }
}

/// Buddy, in the colour or holiday outfit of the app icon that's picked.
struct BuddyImage: View {
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    var height: CGFloat = 104
    var mood: BuddyMood = .smile
    var growth: Int? = nil
    var interactive: Bool = false

    var body: some View {
        LivingBuddy(
            picture: Image(SeasonLook.outfit(icon).buddy),
            mood: mood,
            hasLightFace: SeasonLook.outfit(icon) == .white,
            growth: growth,
            interactive: interactive
        )
        .frame(height: height)
        .rotationEffect(.degrees(6))
    }
}

/// How much of the budget is used, with a few words under it.
struct BuddyProgress: View {
    let progress: Double
    let leading: String
    let trailing: String
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        let fill = progress >= 1 ? H2Theme.overBudget : Color(red: 0.55, green: 0.94, blue: 0.69)

        VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule()
                        .fill(fill)
                        .frame(width: geo.size.width * clamped)
                        .animation(reducesMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8), value: clamped)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            HStack {
                Text(leading)
                Spacer()
                Text(trailing)
                    .contentTransition(.numericText())
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(.white.opacity(0.85))
        }
    }
}

/// A small label & amount that sits inside a hero.
struct HeroAmount: View {
    let label: String
    let amount: String
    var tint: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
            Text(amount)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(tint)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One line in a simple list: a name on the left & an amount on the right.
struct SimpleRow: View {
    let title: String
    var detail: String? = nil
    var amount: String? = nil
    var tint: Color = H2Theme.primaryText
    var showsArrow = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(H2Theme.primaryText)
                if let detail { Text(detail).font(.system(.subheadline, design: .rounded)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            if let amount {
                Text(amount)
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if showsArrow {
                Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}
