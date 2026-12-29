import SwiftUI

extension H2ThemeAccent {
    /// The solid colour behind the big number at the top of every page. White words always sit on it.
    var heroColor: Color { isPlain ? Color(white: 0.13) : Color.black.mix(with: deepTint, by: 0.82, in: .device) }
}

/// Buddy, in the colour or holiday outfit of the app icon that's picked.
struct BuddyImage: View {
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    var height: CGFloat = 104

    var body: some View {
        Image(icon.buddy)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .rotationEffect(.degrees(6))
            .accessibilityHidden(true)
    }
}

/// The one number that matters on a page, with Buddy beside it.
struct BuddyNumber: View {
    let label: String
    let amount: String
    var note: String? = nil
    var noteTint: Color = .white.opacity(0.8)
    var size: CGFloat = 40
    var buddyHeight: CGFloat = 108

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                Text(amount)
                    .font(.system(size: size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let note {
                    Text(note)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(noteTint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            BuddyImage(height: buddyHeight)
        }
    }
}

/// How much of the budget is used, with a few words under it.
struct BuddyProgress: View {
    let progress: Double
    let leading: String
    let trailing: String

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule()
                        .fill(progress >= 1 ? H2Theme.overBudget : Color(red: 0.55, green: 0.94, blue: 0.69))
                        .frame(width: geo.size.width * min(max(progress, 0), 1))
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            HStack {
                Text(leading)
                Spacer()
                Text(trailing)
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(.white.opacity(0.85))
        }
    }
}

/// The same top on Plan, Activity, Wallet, Invest & Buddy.
struct BuddyHero<Extra: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let label: String
    let amount: String
    var note: String? = nil
    var noteTint: Color = .white.opacity(0.8)
    var buddyHeight: CGFloat = 92
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            BuddyNumber(label: label, amount: amount, note: note, noteTint: noteTint, size: 36, buddyHeight: buddyHeight)
            extra
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(store.activeAccent.heroColor, in: .rect(cornerRadius: 28, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

extension BuddyHero where Extra == EmptyView {
    init(label: String, amount: String, note: String? = nil, noteTint: Color = .white.opacity(0.8), buddyHeight: CGFloat = 92) {
        self.init(label: label, amount: amount, note: note, noteTint: noteTint, buddyHeight: buddyHeight) { EmptyView() }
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
                Text(amount).font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
            }
            if showsArrow {
                Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}
