import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - H² Dynamic Light / Dark / Obsidian Royal Design System

extension Color {
    static func h2Dynamic(light: Color, dark: Color) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #elseif canImport(AppKit)
        return Color(NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? NSColor(dark) : NSColor(light)
        })
        #else
        return dark
        #endif
    }
}

/// The same colours as shared/themes.json. Change that file first.
enum H2ThemeAccent: String, CaseIterable, Identifiable, Codable, Sendable {
    case royalPurple = "Royal Purple"
    /// Purple on a truly black background.
    case blackPurple = "Black & Purple"
    case amethystNeon = "Amethyst Glow"
    case midnightViolet = "Midnight Violet"
    case emeraldObsidian = "Obsidian Emerald"
    case teal = "Deep Teal"
    case ocean = "Ocean Blue"
    case rose = "Rose Pink"
    case ruby = "Ruby Red"
    case sunset = "Sunset Orange"
    case gold = "Gold"
    case plainBlack = "Plain Black"
    case plainWhite = "Plain White"

    var id: String { rawValue }

    /// A colour from a newer version of the app falls back to purple, so the account still opens.
    init(from decoder: Decoder) throws {
        self = H2ThemeAccent(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .royalPurple
    }

    var primary: Color {
        switch self {
        case .royalPurple, .blackPurple: return Color(red: 0.486, green: 0.227, blue: 0.929) // #7C3AED
        case .amethystNeon: return Color(red: 0.659, green: 0.333, blue: 0.969) // #A855F7
        case .midnightViolet: return Color(red: 0.388, green: 0.400, blue: 0.945) // #6366F1
        case .emeraldObsidian: return Color(red: 0.043, green: 0.561, blue: 0.400) // #0B8F66
        case .teal: return Color(red: 0.059, green: 0.522, blue: 0.482) // #0F857B
        case .ocean: return Color(red: 0.043, green: 0.455, blue: 0.769) // #0B74C4
        case .rose: return Color(red: 0.859, green: 0.153, blue: 0.467) // #DB2777
        case .ruby: return Color(red: 0.831, green: 0.169, blue: 0.169) // #D42B2B
        case .sunset: return Color(red: 0.761, green: 0.314, blue: 0.047) // #C2500C
        case .gold: return Color(red: 0.604, green: 0.420, blue: 0.031) // #9A6B08
        case .plainBlack: return Color(red: 0.322, green: 0.322, blue: 0.357) // #52525B
        case .plainWhite: return Color(red: 0.153, green: 0.153, blue: 0.165) // #27272A
        }
    }

    var highlight: Color {
        switch self {
        case .royalPurple, .blackPurple: return Color(red: 0.753, green: 0.518, blue: 0.988) // #C084FC
        case .amethystNeon: return Color(red: 0.910, green: 0.475, blue: 0.976) // #E879F9
        case .midnightViolet: return Color(red: 0.506, green: 0.549, blue: 0.973) // #818CF8
        case .emeraldObsidian: return Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
        case .teal: return Color(red: 0.176, green: 0.831, blue: 0.749) // #2DD4BF
        case .ocean: return Color(red: 0.220, green: 0.741, blue: 0.973) // #38BDF8
        case .rose: return Color(red: 0.957, green: 0.447, blue: 0.714) // #F472B6
        case .ruby: return Color(red: 0.973, green: 0.443, blue: 0.443) // #F87171
        case .sunset: return Color(red: 0.984, green: 0.573, blue: 0.235) // #FB923C
        case .gold: return Color(red: 0.980, green: 0.800, blue: 0.082) // #FACC15
        case .plainBlack: return Color(red: 0.894, green: 0.894, blue: 0.906) // #E4E4E7
        case .plainWhite: return Color(red: 0.831, green: 0.831, blue: 0.847) // #D4D4D8
        }
    }

    var deepTint: Color {
        switch self {
        case .royalPurple, .blackPurple: return Color(red: 0.231, green: 0.075, blue: 0.490) // #3B137D
        case .amethystNeon: return Color(red: 0.345, green: 0.098, blue: 0.545) // #58198B
        case .midnightViolet: return Color(red: 0.169, green: 0.161, blue: 0.478) // #2B297A
        case .emeraldObsidian: return Color(red: 0.024, green: 0.306, blue: 0.231) // #064E3B
        case .teal: return Color(red: 0.075, green: 0.306, blue: 0.290) // #134E4A
        case .ocean: return Color(red: 0.047, green: 0.247, blue: 0.400) // #0C3F66
        case .rose: return Color(red: 0.435, green: 0.071, blue: 0.224) // #6F1239
        case .ruby: return Color(red: 0.420, green: 0.090, blue: 0.090) // #6B1717
        case .sunset: return Color(red: 0.420, green: 0.165, blue: 0.043) // #6B2A0B
        case .gold: return Color(red: 0.329, green: 0.227, blue: 0.024) // #543A06
        case .plainBlack: return Color(red: 0.153, green: 0.153, blue: 0.165) // #27272A
        case .plainWhite: return Color(red: 0.094, green: 0.094, blue: 0.106) // #18181B
        }
    }

    /// High-contrast accent tint that adapts cleanly to both Light Mode cards and Dark Mode surfaces.
    var inkHighlight: Color { Color.h2Dynamic(light: deepTint, dark: highlight) }

    var isPlain: Bool { self == .plainBlack || self == .plainWhite }
    var isOnBlack: Bool { self == .plainBlack || self == .blackPurple }
    /// Plain Black is always dark & Plain White is always light.
    var colorScheme: ColorScheme? { isOnBlack ? .dark : self == .plainWhite ? .light : nil }
    /// The dark background behind the main card.
    var cardColors: [Color] { [deepTint, Color.black.mix(with: deepTint, by: 0.42, in: .device), Color.black.mix(with: deepTint, by: 0.11, in: .device)] }
}

enum H2Theme {
    /// The colour picked in Settings. The store keeps it up to date.
    nonisolated(unsafe) static var accent: H2ThemeAccent = .royalPurple

    /// A tint of `accent` on white, or of its deep tint on black. The same amounts are used on the web & Android.
    private static func tone(light: Double, dark: Double, lift: Double, plainLight: Double, plainDark: Double) -> Color {
        if accent.isPlain || accent.isOnBlack { return .h2Dynamic(light: Color(white: plainLight), dark: Color(white: plainDark)) }
        return .h2Dynamic(
            light: Color.white.mix(with: accent.primary, by: light, in: .device),
            dark: Color(white: lift).mix(with: accent.deepTint, by: dark, in: .device)
        )
    }
    static var obsidianBlack: Color { tone(light: 0.07, dark: 0.06, lift: 0.003, plainLight: 1, plainDark: 0) }
    static var obsidianSurface: Color { tone(light: 0, dark: 0.2, lift: 0.01, plainLight: 1, plainDark: 0.07) }
    static var obsidianElevated: Color { tone(light: 0.14, dark: 0.32, lift: 0.015, plainLight: 0.955, plainDark: 0.125) }
    static var primaryText: Color { .h2Dynamic(light: Color.black.mix(with: accent.deepTint, by: 0.4, in: .device), dark: .white) }
    static var subtleStroke: Color { .h2Dynamic(light: accent.primary.opacity(0.14), dark: Color.white.opacity(accent.isPlain ? 0.14 : 0.08)) }
    static var trackFill: Color { .h2Dynamic(light: accent.primary.opacity(0.12), dark: Color.white.opacity(0.10)) }

    /// Over budget, card debt and unpaid items. Calm on purpose: red is only for deleting and errors.
    static var overBudget: Color { accent.isPlain ? Color(red: 0.96, green: 0.68, blue: 0.38) : Color(red: 0.98, green: 0.6, blue: 0.78) }
    /// A colour of its own in the plain themes. Every other theme uses its own highlight, so nothing clashes.
    static func pop(_ natural: Color) -> Color { accent.isPlain ? natural : accent.highlight }
    /// The circle behind Buddy.
    static func globe(_ place: BuddyPlace) -> Color { accent.isPlain ? place.tint : accent.highlight.mix(with: .white, by: 0.3, in: .device) }
    /// Something needs a look. Not an error.
    static var notice: Color { pop(.orange) }
    static let royalPurple = Color(red: 0.486, green: 0.227, blue: 0.929)     // #7C3AED
    static let royalViolet = Color(red: 0.659, green: 0.333, blue: 0.969)     // #A855F7
    static let orchidGlow = Color(red: 0.753, green: 0.518, blue: 0.988)      // #C084FC
    static let deepPlum = Color(red: 0.176, green: 0.071, blue: 0.345)        // #2D1258

    static func accentGradient(accent: H2ThemeAccent = .royalPurple) -> LinearGradient {
        LinearGradient(
            colors: [accent.highlight, accent.primary, accent.deepTint],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// One plain colour, so the numbers stand out.
    static func obsidianBackdrop(accent: H2ThemeAccent = .royalPurple) -> some View {
        obsidianBlack.ignoresSafeArea()
    }

    static func borderGradient(accent: H2ThemeAccent = .royalPurple) -> LinearGradient {
        LinearGradient(
            colors: [subtleStroke, subtleStroke],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct H2ObsidianCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 20
    var accent: H2ThemeAccent = .royalPurple
    var glowIntensity: Double = 0.16

    func body(content: Content) -> some View {
        content
            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: max(cornerRadius, 30), style: .continuous))
    }
}

/// One column on a phone, two side by side once there's room: an open iPhone Duo on its side, iPad & Mac.
/// It goes by the space it's given, so folding or Split View just moves things over & nothing is lost.
nonisolated private struct H2ColumnsLayoutState: Equatable, Sendable {
    let isWide: Bool
    let divisionGap: CGFloat
}

struct H2Columns<Leading: View, Trailing: View>: View {
    static var wideWidth: CGFloat { 640 }
    var spacing: CGFloat = 16
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @State private var isWide = false
    @State private var divisionGap: CGFloat = 0

    var body: some View {
        let horizontalSpacing = divisionGap > 0 ? divisionGap : spacing
        let layout = isWide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: horizontalSpacing))
            : AnyLayout(VStackLayout(spacing: spacing))
        layout {
            VStack(spacing: spacing) { leading }.frame(maxWidth: .infinity)
            VStack(spacing: spacing) { trailing }.frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: H2ColumnsLayoutState.self) { proxy in
            #if os(iOS)
            if #available(iOS 27.1, *),
               let division = proxy.reservedRegions(kind: .division).first {
                let frame = division.frame
                if frame.height > frame.width {
                    return H2ColumnsLayoutState(isWide: true, divisionGap: frame.width)
                }
                return H2ColumnsLayoutState(isWide: false, divisionGap: 0)
            }
            #endif
            return H2ColumnsLayoutState(isWide: proxy.size.width >= Self.wideWidth, divisionGap: 0)
        } action: { state in
            isWide = state.isWide
            divisionGap = state.divisionGap
        }
    }
}

enum H2TextAutocapitalization {
    case never, words, sentences, characters
}

extension ToolbarItemPlacement {
    static var h2Leading: ToolbarItemPlacement {
        #if os(iOS) || os(visionOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    static var h2Trailing: ToolbarItemPlacement {
        #if os(iOS) || os(visionOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }
}

extension View {
    /// Keeps a single column comfortable to read on a big screen.
    func h2ReadableWidth(_ width: CGFloat = 760) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }

    func h2ObsidianCard(
        cornerRadius: CGFloat = 20,
        accent: H2ThemeAccent = .royalPurple,
        glow: Double = 0.16
    ) -> some View {
        modifier(H2ObsidianCardModifier(cornerRadius: cornerRadius, accent: accent, glowIntensity: glow))
    }

    @ViewBuilder
    func h2InlineNavigationTitle() -> some View {
        #if os(iOS) || os(visionOS)
        self.toolbarTitleDisplayMode(.inlineLarge)
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2DecimalKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2URLKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.URL)
            .textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2EmailKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2Autocap(_ mode: H2TextAutocapitalization) -> some View {
        #if os(iOS)
        switch mode {
        case .never: self.textInputAutocapitalization(.never)
        case .words: self.textInputAutocapitalization(.words)
        case .sentences: self.textInputAutocapitalization(.sentences)
        case .characters: self.textInputAutocapitalization(.characters)
        }
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2HideScrollBackground() -> some View {
        #if os(iOS) || os(macOS) || os(visionOS)
        self.scrollContentBackground(.hidden)
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2InteractiveKeyboardDismiss() -> some View {
        #if os(iOS) || os(visionOS)
        self.scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    @ViewBuilder
    func h2WheelPickerStyle() -> some View {
        #if os(iOS)
        self.pickerStyle(.wheel)
        #else
        self.pickerStyle(.menu)
        #endif
    }

    @ViewBuilder
    func h2StatusBarHidden(_ hidden: Bool) -> some View {
        #if os(iOS)
        self.statusBarHidden(hidden)
        #else
        self
        #endif
    }
}

/// Interactive H² Money Emblem button: opens Settings directly when `action` is supplied (e.g. main home stage), or launches quick `$` coin play + Settings shortcut on sub-tabs.
struct H2LogoSettingsButton: View {
    @EnvironmentObject var store: AppDataStore
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    var size: CGFloat = 32
    var showBadge: Bool = true
    var action: (() -> Void)? = nil

    @State private var flipTurns = 0
    @State private var showingCoinSheet = false

    var body: some View {
        Button {
            H2Haptic.tap()
            if let action {
                action()
            } else {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.62)) {
                    flipTurns += 1
                }
                showingCoinSheet = true
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(icon.logo)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                            .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1)
                    )
                    .shadow(color: store.activeAccent.primary.opacity(0.45), radius: 6, x: 0, y: 2)
                    .rotation3DEffect(.degrees(Double(flipTurns) * 360), axis: (x: 0, y: 1, z: 0))

                if showBadge {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: max(8, size * 0.28), weight: .bold))
                        .foregroundStyle(.white)
                        .padding(size * 0.08)
                        .background(
                            Circle()
                                .fill(store.activeAccent.primary)
                                .overlay(Circle().stroke(H2Theme.obsidianBlack, lineWidth: 1.2))
                        )
                        .offset(x: 3, y: 3)
                }
            }
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                if action == nil {
                    H2Haptic.success()
                    store.shouldOpenSettings = true
                }
            }
        )
        .sheet(isPresented: $showingCoinSheet) {
            H2DollarCoinPlaySheet(onOpenSettings: {
                showingCoinSheet = false
                store.shouldOpenSettings = true
            })
            .environmentObject(store)
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .accessibilityLabel(action == nil ? store.l("Quick Coin & Settings") : store.l("Open Settings"))
    }
}

private struct H2DollarCoinPlaySheet: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic

    var onOpenSettings: () -> Void

    @State private var dollarTurns = 0
    @State private var centTurns = 0
    @State private var coinFlipHeads: Bool? = nil
    @State private var quickAmountText = "45.00"
    @State private var tipPercent = 15

    private var baseAmount: Double {
        max(0, HalalMath.amount(quickAmountText) ?? 0)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        HStack(spacing: 22) {
                            Button {
                                H2Haptic.success()
                                withAnimation(.spring(response: 0.48, dampingFraction: 0.58)) {
                                    dollarTurns += 1
                                    coinFlipHeads = Bool.random()
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    ZStack {
                                        Circle()
                                            .fill(RadialGradient(
                                                colors: [store.activeAccent.inkHighlight, store.activeAccent.primary, H2Theme.obsidianSurface],
                                                center: UnitPoint(x: 0.3, y: 0.25),
                                                startRadius: 2,
                                                endRadius: 34
                                            ))
                                        Circle().stroke(.white.opacity(0.35), lineWidth: 1.5)
                                        Text("$")
                                            .font(.system(size: 30, weight: .black, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    .frame(width: 62, height: 62)
                                    .rotation3DEffect(.degrees(Double(dollarTurns) * 360), axis: (x: 0, y: 1, z: 0))
                                    .shadow(color: store.activeAccent.primary.opacity(0.4), radius: 8, y: 3)

                                    Text(store.l("Flip $"))
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.h2Press)

                            Button {
                                H2Haptic.tap()
                                withAnimation(.spring(response: 0.48, dampingFraction: 0.58)) {
                                    centTurns += 1
                                    coinFlipHeads = Bool.random()
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    BudCoinBadge(size: 62)
                                        .rotation3DEffect(.degrees(Double(centTurns) * 360), axis: (x: 0, y: 1, z: 0))
                                    Text(store.l("Flip ¢"))
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.h2Press)
                        }
                        .padding(.top, 4)

                        if let coinFlipHeads {
                            Label(
                                coinFlipHeads ? store.l("Heads — Treat yourself lightly or save half!") : store.l("Tails — Tuck the extra into your goal!"),
                                systemImage: coinFlipHeads ? "sparkles" : "leaf.fill"
                            )
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                        }

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Left now"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(store.money(store.moneyLeft))
                                    .font(.headline.bold().monospacedDigit())
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("After debts"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(store.money(store.moneyAfterDebt))
                                    .font(.headline.bold().monospacedDigit())
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(store.l("Quick Tip Split"))
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(store.money(baseAmount * (1.0 + Double(tipPercent) / 100.0)))
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(.green)
                            }
                            HStack(spacing: 8) {
                                TextField("45.00", text: $quickAmountText)
                                    .h2DecimalKeyboard()
                                    .font(.subheadline.bold().monospacedDigit())
                                    .padding(8)
                                    .background(H2Theme.obsidianSurface, in: RoundedRectangle(cornerRadius: 10))
                                ForEach([10, 15, 18, 20], id: \.self) { pct in
                                    Button("\(pct)%") {
                                        H2Haptic.tap()
                                        tipPercent = pct
                                    }
                                    .font(.caption.bold())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(tipPercent == pct ? store.activeAccent.primary : H2Theme.obsidianSurface, in: Capsule())
                                    .foregroundStyle(.white)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 14))

                        Button {
                            onOpenSettings()
                        } label: {
                            Label(store.l("Open Settings & Power Tools"), systemImage: "gearshape.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("$ & ¢ Quick Pulse"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Buddy's chat, one tap away on every page

extension EnvironmentValues {
    /// Off inside Buddy's own pages, so the chat never opens on top of itself.
    @Entry var offersBuddy = true
}

/// Sits at the top left of every page & opens Buddy's chat.
struct AskBuddyButton: View {
    @EnvironmentObject private var store: AppDataStore
    /// Set on Home, where there's no navigation bar to draw a background.
    var ink: Color?
    @State private var isOpen = false

    var body: some View {
        Button { H2Haptic.tap(); isOpen = true } label: {
            if let ink {
                Image(systemName: "sparkles").font(.system(size: 17, weight: .bold)).foregroundStyle(ink)
                    .frame(width: 40, height: 40).background(ink.opacity(0.12), in: .circle).frame(width: 44, height: 44).contentShape(.circle)
            } else {
                Image(systemName: "sparkles").foregroundStyle(store.activeAccent.inkHighlight)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.l("Ask Buddy H²"))
        .sheet(isPresented: $isOpen) { PlanGate(feature: .coach) { AICoachView() }.h2Sheet(store) }
    }
}

// MARK: - Universal Currency Quick-Bar & Searchable World Picker

struct H2PinnedCurrencyBar: View {
    @Binding var selection: SupportedCurrency
    var accent: H2ThemeAccent = .royalPurple
    var onOpenAllCurrencies: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SupportedCurrency.pinned) { curr in
                    let isSelected = selection == curr
                    Button {
                        selection = curr
                    } label: {
                        HStack(spacing: 5) {
                            Text(curr.flagEmoji)
                                .font(.caption)
                            Text("\(curr.rawValue) (\(curr.symbolPrefix))")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isSelected ? accent.primary : H2Theme.obsidianElevated)
                        )
                        .overlay(
                            Capsule().stroke(isSelected ? accent.highlight : H2Theme.subtleStroke, lineWidth: 1)
                        )
                        .foregroundStyle(isSelected ? .white : H2Theme.primaryText)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    onOpenAllCurrencies()
                } label: {
                    let isCustomSelected = !SupportedCurrency.pinned.contains(selection)
                    HStack(spacing: 4) {
                        if isCustomSelected {
                            Text(selection.flagEmoji)
                                .font(.caption)
                            Text(selection.rawValue)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                        } else {
                            Image(systemName: "globe")
                                .font(.caption2.bold())
                            Text("All (\(SupportedCurrency.allCases.count))")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(isCustomSelected ? accent.primary : H2Theme.obsidianElevated)
                    )
                    .overlay(
                        Capsule().stroke(isCustomSelected ? accent.highlight : H2Theme.subtleStroke, lineWidth: 1)
                    )
                    .foregroundStyle(isCustomSelected ? .white : H2Theme.primaryText)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 2)
        }
    }
}

struct H2CADComparisonStrip: View {
    let selectedCurrency: SupportedCurrency
    var accent: H2ThemeAccent = .royalPurple
    var onRefreshed: (() -> Void)? = nil

    @State private var isRefreshing = false
    @State private var refreshTick = 0

    private var comparisonCurrencies: [SupportedCurrency] {
        var list: [SupportedCurrency] = [.usd, .omr]
        if selectedCurrency != .cad && selectedCurrency != .usd && selectedCurrency != .omr {
            list.append(selectedCurrency)
        }
        return list
    }

    var body: some View {
        let _ = refreshTick
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("🇨🇦 vs World FX • \(SupportedCurrency.lastFXSyncDescription)")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task {
                        isRefreshing = true
                        await SupportedCurrency.refreshLiveRates()
                        isRefreshing = false
                        refreshTick += 1
                        onRefreshed?()
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isRefreshing {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption2.bold())
                        }
                        Text(isRefreshing ? "Syncing..." : "Refresh")
                            .font(.caption2.bold())
                    }
                    .foregroundStyle(accent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                ForEach(comparisonCurrencies) { curr in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(curr.flagEmoji) 1 CAD = \(SupportedCurrency.formattedExchangeRate(from: .cad, to: curr))")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(H2Theme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("1 \(curr.rawValue) = \(SupportedCurrency.formattedExchangeRate(from: curr, to: .cad))")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(curr == selectedCurrency ? accent.primary.opacity(0.18) : H2Theme.obsidianElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(curr == selectedCurrency ? accent.highlight.opacity(0.6) : H2Theme.subtleStroke, lineWidth: 1)
                    )
                }
            }
        }
        .padding(.top, 2)
        .task {
            if SupportedCurrency.fxRateSourceLabel != "Live CAD FX" {
                await SupportedCurrency.refreshLiveRates()
                refreshTick += 1
            }
        }
    }
}

struct H2CurrencyPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: SupportedCurrency
    var accent: H2ThemeAccent = .royalPurple
    var preferredScheme: ColorScheme? = nil

    @State private var searchText = ""
    @State private var isRefreshingFX = false
    @State private var fxTick = 0

    private var filteredPinned: [SupportedCurrency] {
        filter(SupportedCurrency.pinned)
    }

    private var filteredWorld: [SupportedCurrency] {
        filter(SupportedCurrency.worldCurrencies)
    }

    private func filter(_ items: [SupportedCurrency]) -> [SupportedCurrency] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.rawValue.localizedCaseInsensitiveContains(query) ||
            $0.displayName.localizedCaseInsensitiveContains(query) ||
            $0.symbolPrefix.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        let _ = fxTick
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: accent)

                List {
                    Section("CAD Comparison Benchmark • \(SupportedCurrency.lastFXSyncDescription)") {
                        H2CADComparisonStrip(selectedCurrency: selection, accent: accent) {
                            fxTick += 1
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    if !filteredPinned.isEmpty {
                        Section("Pinned Currencies") {
                            ForEach(filteredPinned) { curr in
                                currencyRow(curr, isPinned: true)
                            }
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }

                    if !filteredWorld.isEmpty {
                        Section("All World Currencies (\(filteredWorld.count))") {
                            ForEach(filteredWorld) { curr in
                                currencyRow(curr, isPinned: false)
                            }
                        }
                        .listRowBackground(H2Theme.obsidianSurface)
                    }
                }
                .h2HideScrollBackground()
                .h2InteractiveKeyboardDismiss()
                .searchable(text: $searchText, prompt: "Search currency code, country, or symbol")
            }
            .navigationTitle("Select Currency")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .h2Leading) {
                    Button {
                        Task {
                            isRefreshingFX = true
                            await SupportedCurrency.refreshLiveRates()
                            isRefreshingFX = false
                            fxTick += 1
                        }
                    } label: {
                        if isRefreshingFX {
                            ProgressView()
                        } else {
                            Label("Refresh FX", systemImage: "arrow.clockwise")
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                await SupportedCurrency.refreshLiveRates()
                fxTick += 1
            }
        }
        .preferredColorScheme(preferredScheme)
    }

    private func currencyRow(_ curr: SupportedCurrency, isPinned: Bool) -> some View {
        Button {
            selection = curr
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Text(curr.flagEmoji)
                    .font(.title3)
                    .frame(width: 34, height: 34)
                    .background(accent.primary.opacity(0.16))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(curr.rawValue)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        if isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(accent.inkHighlight)
                        }
                    }
                    Text(curr.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    if curr == .cad {
                        Text("Base 1.00 CAD")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(accent.inkHighlight)
                        Text("Anchor Currency")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("1 CAD = \(SupportedCurrency.formattedExchangeRate(from: .cad, to: curr))")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(accent.inkHighlight)
                        Text("1 \(curr.rawValue) = \(SupportedCurrency.formattedExchangeRate(from: curr, to: .cad))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                if selection == curr {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(accent.inkHighlight)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Accent Hex (shared with Live Activity / widgets)

extension H2ThemeAccent {
    /// Hex of `primary`, used to tint surfaces rendered outside the app (Dynamic Island, PDF reports).
    var primaryHex: String {
        switch self {
        case .royalPurple, .blackPurple: return "7C3AED"
        case .amethystNeon: return "A855F7"
        case .midnightViolet: return "6366F1"
        case .emeraldObsidian: return "0B8F66"
        case .teal: return "0F857B"
        case .ocean: return "0B74C4"
        case .rose: return "DB2777"
        case .ruby: return "D42B2B"
        case .sunset: return "C2500C"
        case .gold: return "9A6B08"
        case .plainBlack: return "52525B"
        case .plainWhite: return "27272A"
        }
    }

    /// Hex of `highlight`.
    var highlightHex: String {
        switch self {
        case .royalPurple, .blackPurple: return "C084FC"
        case .amethystNeon: return "E879F9"
        case .midnightViolet: return "818CF8"
        case .emeraldObsidian: return "34D399"
        case .teal: return "2DD4BF"
        case .ocean: return "38BDF8"
        case .rose: return "F472B6"
        case .ruby: return "F87171"
        case .sunset: return "FB923C"
        case .gold: return "FACC15"
        case .plainBlack: return "E4E4E7"
        case .plainWhite: return "D4D4D8"
        }
    }
}
