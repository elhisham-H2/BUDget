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

/// The cards, one behind the other in their own colours. Tap one to open it.
struct CardStack<Menu: View>: View {
    @EnvironmentObject private var store: AppDataStore
    let cards: [WalletCard]
    var onOpen: (WalletCard) -> Void
    @ViewBuilder var menu: (WalletCard) -> Menu

    var body: some View {
        VStack(spacing: -40) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                Button { onOpen(card) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.nickname)
                                .font(.system(.title3, design: .rounded, weight: .heavy))
                                .lineLimit(1)
                            Text(card.isCredit ? "\(store.l("You owe")) ••\(card.last4)" : "••\(card.last4)")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .opacity(0.85)
                        }
                        Spacer(minLength: 8)
                        Text(store.money(card.isCredit ? card.currentBalance : card.available))
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .tracking(-0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .frame(maxWidth: .infinity, minHeight: index == cards.count - 1 ? 108 : 138, alignment: .top)
                    .background(card.gradient, in: .rect(cornerRadius: 38, style: .continuous))
                    .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 38, style: .continuous).stroke(.white.opacity(0.14), lineWidth: 1) }
                    .contentShape(.rect(cornerRadius: 38))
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
