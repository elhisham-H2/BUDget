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
                        Button {
                            if selection != option.value {
                                H2Haptic.selection()
                            } else {
                                H2Haptic.light(0.45)
                            }
                            withAnimation(reducesMotion ? nil : .spring(response: 0.32, dampingFraction: 0.8)) { selection = option.value }
                        } label: {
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

/// Realistic metallic EMV chip for credit & debit cards.
struct CardEMVChipView: View {
    let style: CardChipStyle
    var compact: Bool = false

    private var gradientColors: [Color] {
        switch style {
        case .goldEMV:
            return [Color(red: 0.98, green: 0.86, blue: 0.50), Color(red: 0.78, green: 0.57, blue: 0.16)]
        case .silverEMV:
            return [Color(red: 0.92, green: 0.95, blue: 0.98), Color(red: 0.56, green: 0.63, blue: 0.71)]
        case .obsidianEMV:
            return [Color(red: 0.28, green: 0.29, blue: 0.34), Color(red: 0.10, green: 0.11, blue: 0.14)]
        case .none:
            return []
        }
    }

    var body: some View {
        if style != .none {
            let w: CGFloat = compact ? 30 : 42
            let h: CGFloat = compact ? 22 : 30
            let lineColor: Color = style == .obsidianEMV ? .white.opacity(0.28) : .black.opacity(0.28)
            ZStack {
                RoundedRectangle(cornerRadius: compact ? 5 : 7, style: .continuous)
                    .fill(LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                // Subtle EMV contact trace lines
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Rectangle().fill(lineColor).frame(height: 0.7)
                    }
                    .frame(maxWidth: .infinity)
                    Rectangle().fill(lineColor).frame(width: 0.7)
                    VStack(spacing: 0) {
                        Rectangle().fill(lineColor).frame(height: 0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
                RoundedRectangle(cornerRadius: compact ? 2.5 : 3.5, style: .continuous)
                    .stroke(lineColor, lineWidth: 0.8)
                    .padding(.horizontal, w * 0.24)
                    .padding(.vertical, h * 0.22)
                RoundedRectangle(cornerRadius: compact ? 5 : 7, style: .continuous)
                    .stroke(.white.opacity(0.35), lineWidth: 0.8)
            }
            .frame(width: w, height: h)
            .shadow(color: .black.opacity(0.24), radius: 2, y: 1)
            .accessibilityHidden(true)
        }
    }
}

/// Network emblem badge matching real physical bank cards.
struct CardNetworkWordmark: View {
    let network: CardNetwork
    let ink: Color
    var compact: Bool = false

    var body: some View {
        switch network {
        case .visa:
            Text("VISA")
                .font(.system(size: compact ? 13 : 16, weight: .black, design: .serif))
                .italic()
                .tracking(0.6)
                .foregroundStyle(ink)
        case .mastercard:
            HStack(spacing: compact ? -6 : -8) {
                Circle()
                    .fill(Color(red: 0.92, green: 0.0, blue: 0.11).opacity(0.92))
                    .frame(width: compact ? 16 : 21, height: compact ? 16 : 21)
                Circle()
                    .fill(Color(red: 0.97, green: 0.62, blue: 0.11).opacity(0.92))
                    .frame(width: compact ? 16 : 21, height: compact ? 16 : 21)
            }
        case .amex:
            Text("AMEX")
                .font(.system(size: compact ? 9 : 11, weight: .black, design: .rounded))
                .tracking(0.8)
                .padding(.horizontal, compact ? 5 : 7)
                .padding(.vertical, 2.5)
                .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(ink.opacity(0.45), lineWidth: 0.8))
                .foregroundStyle(ink)
        case .interacDebit:
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(red: 0.98, green: 0.78, blue: 0.14))
                    .frame(width: compact ? 8 : 10, height: compact ? 8 : 10)
                Text("Interac")
                    .font(.system(size: compact ? 10.5 : 12.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink)
            }
        case .appleCash:
            Label("Cash", systemImage: "applelogo")
                .font(.system(size: compact ? 10.5 : 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
        case .cash:
            Text("CASH")
                .font(.system(size: compact ? 9.5 : 11, weight: .black, design: .rounded))
                .tracking(0.8)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.white.opacity(0.18), in: Capsule())
                .foregroundStyle(ink)
        }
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
        let fontDesign = card.fontStyle.design

        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            // Top strip: Issuer / Nickname + Network emblem & contactless waves
            HStack(alignment: .top, spacing: 10) {
                if let emoji = card.customEmoji, !emoji.isEmpty {
                    Text(emoji)
                        .font(.system(size: compact ? 20 : 24))
                        .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Image(systemName: card.resolvedSymbolName)
                        .font(.system(size: compact ? 13 : 16, weight: .bold))
                        .foregroundStyle(ink)
                        .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(card.nickname)
                            .font(.system(compact ? .headline : .title3, design: fontDesign, weight: .heavy))
                            .lineLimit(1)
                        if card.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2.bold())
                                .opacity(0.85)
                        }
                        if let tag = card.accentTagText, !tag.isEmpty {
                            Text(tag.uppercased())
                                .font(.system(size: 8.5, weight: .black, design: .rounded))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(.white.opacity(0.22), in: Capsule())
                        }
                    }
                    HStack(spacing: 5) {
                        Text(card.issuer.isEmpty ? card.network.rawValue : card.issuer)
                            .font(.system(.caption, design: fontDesign, weight: .bold))
                            .opacity(0.82)
                            .lineLimit(1)
                        if compact {
                            Text("•••• \(card.last4)")
                                .font(.system(.caption, design: .monospaced, weight: .bold))
                                .opacity(0.78)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 6)

                VStack(alignment: .trailing, spacing: 3) {
                    HStack(spacing: 6) {
                        if card.isApplePayLinked {
                            Image(systemName: "wave.3.right")
                                .font(.system(size: compact ? 11 : 14, weight: .bold))
                                .opacity(0.82)
                        }
                        CardNetworkWordmark(network: card.network, ink: ink, compact: compact)
                    }
                    if compact {
                        Text(formattedBalance)
                            .font(.system(size: 20, weight: .heavy, design: fontDesign))
                            .monospacedDigit()
                            .tracking(-0.5)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                }
            }

            if !compact {
                // Physical card center: Metallic EMV Chip + Card Balance
                HStack(alignment: .center) {
                    CardEMVChipView(style: card.chipStyle, compact: false)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(card.isCredit ? "BALANCE" : "AVAILABLE")
                            .font(.system(size: 8.5, weight: .bold, design: fontDesign))
                            .tracking(0.9)
                            .opacity(0.68)
                        Text(formattedBalance)
                            .font(.system(size: 27, weight: .heavy, design: fontDesign))
                            .monospacedDigit()
                            .tracking(-0.7)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                }

                // Embossed/Printed PAN Line
                Text("••••   ••••   ••••   \(card.last4)")
                    .font(.system(.title3, design: card.fontStyle == .rounded ? .monospaced : fontDesign, weight: .bold))
                    .tracking(1.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                // Cardholder + VALID THRU + Points footer
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("CARDHOLDER")
                            .font(.system(size: 8, weight: .bold, design: fontDesign))
                            .tracking(0.8)
                            .opacity(0.62)
                        Text((card.cardholderName?.isEmpty == false ? card.cardholderName : card.issuer)?.uppercased() ?? "CARDHOLDER")
                            .font(.system(.caption, design: fontDesign, weight: .bold))
                            .lineLimit(1)
                    }
                    if let exp = card.formattedExpiry {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("VALID THRU")
                                .font(.system(size: 8, weight: .bold, design: fontDesign))
                                .tracking(0.8)
                                .opacity(0.62)
                            Text(exp)
                                .font(.system(.caption, design: .monospaced, weight: .bold))
                        }
                    }
                    Spacer(minLength: 4)
                    if card.rewardsPoints > 0 {
                        Label("\(card.rewardsPoints) pts", systemImage: "star.fill")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(.black.opacity(0.24), in: Capsule())
                    }
                }
            } else if card.chipStyle != .none {
                // Subtle top of EMV chip peeks inside the Wallet Stack!
                HStack(spacing: 8) {
                    CardEMVChipView(style: card.chipStyle, compact: true)
                    Text(card.isCredit ? "CREDIT" : "DEBIT")
                        .font(.system(size: 8.5, weight: .black, design: fontDesign))
                        .tracking(1.0)
                        .opacity(0.55)
                    Spacer()
                }
            }
        }
        .foregroundStyle(ink)
        .fontDesign(fontDesign)
        .padding(.horizontal, 20)
        .padding(.top, compact ? 15 : 18)
        .padding(.bottom, compact ? 14 : 18)
        .frame(maxWidth: .infinity, minHeight: compact ? 112 : 204, alignment: .topLeading)
        .background {
            CardSurfaceArt(
                colors: [start, end],
                finish: card.finishStyle,
                watermarkSymbol: card.resolvedSymbolName,
                watermarkEmoji: card.customEmoji
            )
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(.white.opacity(0.22), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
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
