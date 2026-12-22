import SwiftUI

// MARK: - H² Obsidian Black & Royal Purple Design System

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
    static let obsidianBlack = Color(red: 0.016, green: 0.008, blue: 0.035)   // #040209
    static let obsidianSurface = Color(red: 0.055, green: 0.027, blue: 0.106) // #0E071B
    static let obsidianElevated = Color(red: 0.090, green: 0.047, blue: 0.165) // #170C2A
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
                colors: [accent.primary.opacity(0.24), accent.deepTint.opacity(0.10), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 460
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [accent.highlight.opacity(0.12), .clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 400
            )
            .ignoresSafeArea()
        }
    }

    static func borderGradient(accent: H2ThemeAccent = .royalPurple) -> LinearGradient {
        LinearGradient(
            colors: [accent.highlight.opacity(0.45), accent.primary.opacity(0.18), .white.opacity(0.06)],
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
                    .fill(H2Theme.obsidianSurface.opacity(0.92))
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
}
