import SwiftUI

/// The top of every page: a few big words, & Buddy busy with whatever the page is about.
struct BuddyHero<Extra: View>: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    let label: String
    let amount: String
    var note: String? = nil
    var place: BuddyPlace = .money
    /// Shorter, for pages where the list matters most.
    var isShort = false
    var mood: BuddyMood? = nil
    @ViewBuilder var extra: Extra

    private var accent: H2ThemeAccent { store.activeAccent }
    private var sky: Color { accent.isOnBlack ? .black : accent == .plainWhite ? Color(white: 0.12) : accent.heroColor }
    private var ground: Color { accent.isOnBlack ? Color(white: 0.085) : accent == .plainWhite ? Color(white: 0.2) : accent.primary.mix(with: .black, by: 0.25, in: .device) }
    private var globe: Color { accent.isPlain ? place.tint : accent.highlight.mix(with: .white, by: 0.5, in: .device) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                BuddySceneView(place: place, picture: Image(SeasonLook.outfit(icon).buddy), globe: globe, ground: isShort ? .clear : ground, hasLightFace: SeasonLook.outfit(icon) == .white, mood: mood)
                    .frame(width: isShort ? 150 : 268)
                    .offset(x: isShort ? 6 : 22, y: isShort ? 2 : 0)
                VStack(alignment: .leading, spacing: 0) {
                    Text(label)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .opacity(0.92)
                    RollingText(amount)
                        .font(.system(size: isShort ? 44 : 54, weight: .heavy, design: .rounded))
                        .tracking(-1.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .contentTransition(.numericText())
                    if let note {
                        Text(note)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .opacity(0.85)
                            .lineLimit(2)
                            .minimumScaleFactor(0.82)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 22)
                .padding(.trailing, isShort ? 136 : 20)
                .padding(.top, 18)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            .frame(height: isShort ? 158 : 398)
            if Extra.self != EmptyView.self {
                VStack(alignment: .leading, spacing: 14) { extra }
                    .padding(.horizontal, 22)
                    .padding(.top, 6)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ground)
            }
        }
        .foregroundStyle(.white)
        .background(alignment: .bottom) { if !isShort { ground.frame(height: 24) } }
        .background(sky)
        .clipShape(.rect(cornerRadius: 40, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

extension BuddyHero where Extra == EmptyView {
    init(label: String, amount: String, note: String? = nil, place: BuddyPlace = .money, isShort: Bool = false) {
        self.init(label: label, amount: amount, note: note, place: place, isShort: isShort) { EmptyView() }
    }
}

/// Big round buttons for moving between the parts of a page.
struct PillPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.value) { option in
                        let isOn = option.value == selection
                        Button { withAnimation(reducesMotion ? nil : .spring(response: 0.32, dampingFraction: 0.8)) { selection = option.value } } label: {
                            Text(option.title)
                                .font(.system(.headline, design: .rounded, weight: .heavy))
                                .foregroundStyle(isOn ? H2Theme.obsidianBlack : H2Theme.primaryText)
                                .padding(.horizontal, 18)
                                .frame(minHeight: 46)
                                .background(isOn ? H2Theme.primaryText : H2Theme.obsidianElevated, in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                        .id(option.value)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: selection) { withAnimation { scroll.scrollTo(selection, anchor: .center) } }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Details that stay out of the way until they're wanted.
struct MoreSection<Content: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let title: String
    var icon = "chevron.down"
    @ViewBuilder var content: Content
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 14) {
            Button { withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { isOpen.toggle() } } label: {
                HStack(spacing: 12) {
                    Text(store.l(title))
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .frame(width: 40, height: 40)
                        .background(H2Theme.primaryText.opacity(0.1), in: .circle)
                }
                .padding(.leading, 22)
                .padding(.trailing, 14)
                .frame(minHeight: 68)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 34, style: .continuous))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(store.l(isOpen ? "Open" : "Closed"))
            if isOpen { content.transition(.opacity.combined(with: .move(edge: .top))) }
        }
    }
}

extension View {
    /// The heading above a list.
    func h2Heading() -> some View {
        font(.system(.title2, design: .rounded, weight: .heavy))
            .tracking(-0.4)
            .foregroundStyle(H2Theme.primaryText)
    }
}

/// Reusable customizable card surface used in `CardStack`, live editor previews & card details.
struct WalletCardSurfaceView: View {
    let card: WalletCard
    var compact: Bool = true
    var formattedBalance: String

    var body: some View {
        let start = Color(hex: card.colorStartHex) ?? H2Theme.royalPurple
        let end = Color(hex: card.colorEndHex) ?? H2Theme.obsidianSurface
        let ink = card.effectiveTextColor

        VStack(alignment: .leading, spacing: compact ? 8 : 16) {
            HStack(alignment: .top, spacing: 10) {
                if let emoji = card.customEmoji, !emoji.isEmpty {
                    Text(emoji)
                        .font(.system(size: compact ? 22 : 28))
                        .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Image(systemName: card.resolvedSymbolName)
                        .font(.system(size: compact ? 15 : 19, weight: .bold))
                        .foregroundStyle(ink)
                        .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(card.nickname)
                            .font(.system(compact ? .title3 : .title2, design: .rounded, weight: .heavy))
                            .lineLimit(1)
                        if card.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2.bold())
                                .opacity(0.85)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(card.isCredit ? "\(card.issuer) ••\(card.last4)" : "\(card.network.rawValue) ••\(card.last4)")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .opacity(0.86)
                            .lineLimit(1)
                        if let tag = card.accentTagText, !tag.isEmpty {
                            Text(tag.uppercased())
                                .font(.system(size: 9.5, weight: .black, design: .rounded))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.white.opacity(0.22), in: Capsule())
                        }
                    }
                }
                Spacer(minLength: 8)
                Text(formattedBalance)
                    .font(.system(size: compact ? 28 : 32, weight: .heavy, design: .rounded))
                    .tracking(-0.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }

            if !compact {
                Spacer(minLength: 8)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let holder = card.cardholderName, !holder.isEmpty {
                            Text(holder.uppercased())
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .opacity(0.85)
                        }
                        if let exp = card.formattedExpiry {
                            Text("EXP \(exp)")
                                .font(.system(.caption2, design: .monospaced, weight: .bold))
                                .opacity(0.75)
                        }
                    }
                    Spacer()
                    if card.rewardsPoints > 0 {
                        Label("\(card.rewardsPoints) pts", systemImage: "star.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.22), in: Capsule())
                    }
                    if card.isApplePayLinked {
                        Image(systemName: "wave.3.right")
                            .font(.headline.bold())
                            .opacity(0.85)
                    }
                }
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, compact ? 18 : 20)
        .frame(maxWidth: .infinity, minHeight: compact ? 108 : 176, alignment: .topLeading)
        .background {
            CardSurfaceArt(
                colors: [start, end],
                finish: card.finishStyle,
                watermarkSymbol: card.resolvedSymbolName,
                watermarkEmoji: card.customEmoji
            )
            .clipShape(.rect(cornerRadius: 34, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        }
    }
}

/// The cards, one behind the other in their own colours. Tap one to open it.
struct CardStack<Menu: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let cards: [WalletCard]
    var onOpen: (WalletCard) -> Void
    @ViewBuilder var menu: (WalletCard) -> Menu

    var body: some View {
        VStack(spacing: -36) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                Button { onOpen(card) } label: {
                    WalletCardSurfaceView(
                        card: card,
                        compact: true,
                        formattedBalance: store.money(card.isCredit ? card.currentBalance : card.available)
                    )
                    .frame(minHeight: index == cards.count - 1 ? 108 : 136, alignment: .top)
                    .contentShape(.rect(cornerRadius: 34))
                }
                .buttonStyle(.plain)
                .contextMenu { menu(card) }
                .accessibilityElement(children: .combine)
                .zIndex(Double(index))
            }
        }
    }
}

/// A round picture in front of each line of a form.
struct BubbleLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.icon
                .font(.system(size: 17, weight: .bold))
                .frame(width: 42, height: 42)
                .background(.primary.opacity(0.1), in: .circle)
            configuration.title
        }
    }
}

extension View {
    /// The same type, headings, spacing & button colours on every page, sheet & form.
    func h2Look(_ store: AppDataStore) -> some View {
        fontDesign(.rounded)
            .tint(store.activeAccent.controls)
            .headerProminence(.increased)
            .environment(\.defaultMinListRowHeight, 58)
    }

    /// Forms with a round picture in front of each line.
    func h2BubbleForm() -> some View { labelStyle(BubbleLabelStyle()) }
}

#if os(iOS)
enum BigTitles {
    /// Heavy rounded titles in every navigation bar.
    @MainActor static func use() {
        func font(_ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: .heavy)
            let round = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
            return UIFontMetrics(forTextStyle: style).scaledFont(for: round, maximumPointSize: size * 1.4)
        }
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: font(38, .largeTitle), .kern: -1.1]
        UINavigationBar.appearance().titleTextAttributes = [.font: font(21, .headline), .kern: -0.3]
    }
}
#endif
