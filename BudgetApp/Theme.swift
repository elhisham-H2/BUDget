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

enum H2ThemeAccent: String, CaseIterable, Identifiable, Codable, Sendable {
    case royalPurple = "Royal Purple"
    case amethystNeon = "Amethyst Glow"
    case midnightViolet = "Midnight Violet"
    case emeraldObsidian = "Obsidian Emerald"

    var id: String { rawValue }

    var primary: Color {
        switch self {
        case .royalPurple:
            return Color(red: 0.486, green: 0.227, blue: 0.929) // #7C3AED
        case .amethystNeon:
            return Color(red: 0.659, green: 0.333, blue: 0.969) // #A855F7
        case .midnightViolet:
            return Color(red: 0.388, green: 0.400, blue: 0.945) // #6366F1
        case .emeraldObsidian:
            return Color(red: 0.063, green: 0.725, blue: 0.506) // #10B981
        }
    }

    var highlight: Color {
        switch self {
        case .royalPurple:
            return Color(red: 0.753, green: 0.518, blue: 0.988) // #C084FC
        case .amethystNeon:
            return Color(red: 0.910, green: 0.475, blue: 0.976) // #E879F9
        case .midnightViolet:
            return Color(red: 0.506, green: 0.549, blue: 0.973) // #818CF8
        case .emeraldObsidian:
            return Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
        }
    }

    /// High-contrast accent tint that adapts cleanly to both Light Mode cards and Dark Mode obsidian surfaces.
    var inkHighlight: Color {
        Color.h2Dynamic(light: deepTint, dark: highlight)
    }

    var deepTint: Color {
        switch self {
        case .royalPurple:
            return Color(red: 0.231, green: 0.075, blue: 0.490) // #3B137D
        case .amethystNeon:
            return Color(red: 0.345, green: 0.098, blue: 0.545)
        case .midnightViolet:
            return Color(red: 0.169, green: 0.161, blue: 0.478)
        case .emeraldObsidian:
            return Color(red: 0.024, green: 0.306, blue: 0.231)
        }
    }
}

enum H2Theme {
    static let obsidianBlack = Color.h2Dynamic(
        light: Color(red: 0.957, green: 0.945, blue: 0.992), // #F4F1FD Pearl Alabaster
        dark: Color(red: 0.016, green: 0.008, blue: 0.035)   // #040209 Obsidian Black
    )

    static let obsidianSurface = Color.h2Dynamic(
        light: Color.white,                                   // Crisp White Card
        dark: Color(red: 0.055, green: 0.027, blue: 0.106)   // #0E071B Obsidian Surface
    )

    static let obsidianElevated = Color.h2Dynamic(
        light: Color(red: 0.925, green: 0.906, blue: 0.988), // #ECE7FC Soft Lavender Well
        dark: Color(red: 0.090, green: 0.047, blue: 0.165)   // #170C2A Obsidian Elevated
    )

    static let primaryText = Color.h2Dynamic(
        light: Color(red: 0.094, green: 0.051, blue: 0.180), // #180D2E Deep Ink
        dark: Color.white
    )

    static let subtleStroke = Color.h2Dynamic(
        light: Color(red: 0.486, green: 0.227, blue: 0.929).opacity(0.14),
        dark: Color.white.opacity(0.08)
    )

    static let trackFill = Color.h2Dynamic(
        light: Color(red: 0.486, green: 0.227, blue: 0.929).opacity(0.12),
        dark: Color.white.opacity(0.10)
    )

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

    static func obsidianBackdrop(accent: H2ThemeAccent = .royalPurple) -> some View {
        ZStack {
            obsidianBlack.ignoresSafeArea()

            RadialGradient(
                colors: [accent.primary.opacity(0.18), accent.deepTint.opacity(0.07), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 460
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [accent.highlight.opacity(0.10), .clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 400
            )
            .ignoresSafeArea()
        }
    }

    static func borderGradient(accent: H2ThemeAccent = .royalPurple) -> LinearGradient {
        LinearGradient(
            colors: [accent.highlight.opacity(0.45), accent.primary.opacity(0.20), subtleStroke],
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
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(H2Theme.obsidianSurface.opacity(0.95))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(H2Theme.borderGradient(accent: accent), lineWidth: 1)
                    )
            )
            .shadow(color: accent.primary.opacity(glowIntensity), radius: 14, x: 0, y: 6)
    }
}

extension View {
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
        self.navigationBarTitleDisplayMode(.inline)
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
}

/// Interactive H² Money Emblem button that opens Settings (`SettingsAndToolsView`) from anywhere in the app.
struct H2LogoSettingsButton: View {
    @EnvironmentObject var store: AppDataStore
    var size: CGFloat = 32
    var showBadge: Bool = true
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            if let action {
                action()
            } else {
                store.shouldOpenSettings = true
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image("AppLogo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                            .stroke(H2Theme.borderGradient(accent: store.activeAccent), lineWidth: 1)
                    )
                    .shadow(color: store.activeAccent.primary.opacity(0.45), radius: 6, x: 0, y: 2)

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
        .accessibilityLabel("Open Settings")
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
                ToolbarItem(placement: .topBarLeading) {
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
        case .royalPurple: return "7C3AED"
        case .amethystNeon: return "A855F7"
        case .midnightViolet: return "6366F1"
        case .emeraldObsidian: return "10B981"
        }
    }

    /// Hex of `highlight`.
    var highlightHex: String {
        switch self {
        case .royalPurple: return "C084FC"
        case .amethystNeon: return "E879F9"
        case .midnightViolet: return "818CF8"
        case .emeraldObsidian: return "34D399"
        }
    }
}
