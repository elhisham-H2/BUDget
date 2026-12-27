import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app icons to pick from. The same names & pictures are used on the web & Android.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case classic, amethyst, midnight, emerald, teal, ocean, rose, ruby, sunset, gold, black, white
    case ramadan, eid, christmas, easter, hanukkah, roshhashanah, diwali, holi, vaisakhi, vesak, mahavir, nowruz, lunarnewyear, solstice, kwanzaa, newyear

    static let key = "appIcon"
    static var current: AppIconChoice { UserDefaults.standard.string(forKey: key).flatMap(AppIconChoice.init) ?? .classic }

    var id: String { rawValue }
    var logo: String { self == .classic ? "AppLogo" : "Logo\(rawValue.capitalized)" }
    static let holidays = allCases.filter { $0.isHoliday }
    static let colours = allCases.filter { !$0.isHoliday }
    var isHoliday: Bool {
        switch self {
        case .classic, .amethyst, .midnight, .emerald, .teal, .ocean, .rose, .ruby, .sunset, .gold, .black, .white: return false
        default: return true
        }
    }
    var title: String {
        switch self {
        case .classic: return "Royal Purple"
        case .amethyst: return "Amethyst Glow"
        case .midnight: return "Midnight Violet"
        case .emerald: return "Obsidian Emerald"
        case .teal: return "Deep Teal"
        case .ocean: return "Ocean Blue"
        case .rose: return "Rose Pink"
        case .ruby: return "Ruby Red"
        case .sunset: return "Sunset Orange"
        case .gold: return "Gold"
        case .black: return "Plain Black"
        case .white: return "Plain White"
        case .ramadan: return "Ramadan"
        case .eid: return "Eid"
        case .christmas: return "Christmas"
        case .easter: return "Easter"
        case .hanukkah: return "Hanukkah"
        case .roshhashanah: return "Rosh Hashanah"
        case .diwali: return "Diwali"
        case .holi: return "Holi"
        case .vaisakhi: return "Vaisakhi"
        case .vesak: return "Vesak"
        case .mahavir: return "Mahavir Jayanti"
        case .nowruz: return "Nowruz"
        case .lunarnewyear: return "Lunar New Year"
        case .solstice: return "Winter Solstice"
        case .kwanzaa: return "Kwanzaa"
        case .newyear: return "New Year"
        }
    }
}

/// Pick a colour for the whole app & a Home Screen icon.
struct LookSection: View {
    @EnvironmentObject private var store: AppDataStore
    @Binding var accent: H2ThemeAccent
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @State private var iconFailed = false

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Colour")).font(.system(.subheadline, design: .rounded, weight: .bold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 10)], spacing: 10) {
                    ForEach(H2ThemeAccent.allCases) { choice in
                        Button { accent = choice } label: { swatch(choice) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l(choice.rawValue))
                            .accessibilityAddTraits(accent == choice ? .isSelected : [])
                    }
                }
                Text(store.l(accent.rawValue)).font(.caption).foregroundStyle(.secondary)
                if accent.isPlain {
                    Text(store.l(accent == .plainBlack ? "Plain Black always uses dark mode." : "Plain White always uses light mode."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)

            #if os(iOS)
            if UIApplication.shared.supportsAlternateIcons {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("App Icon")).font(.system(.subheadline, design: .rounded, weight: .bold))
                    iconRow("Colours", AppIconChoice.colours)
                    iconRow("Holidays", AppIconChoice.holidays)
                    if iconFailed { Text(store.l("The icon couldn't be changed. Try again.")).font(.caption).foregroundStyle(.red) }
                }
                .padding(.vertical, 4)
            }
            #endif
        } header: {
            Text(store.l("Colours & App Icon"))
        }
    }

    private func swatch(_ choice: H2ThemeAccent) -> some View {
        Circle()
            .fill(fill(choice))
            .frame(width: 36, height: 36)
            .overlay(Circle().stroke(Color.gray.opacity(0.5), lineWidth: choice.isPlain ? 1 : 0))
            .overlay {
                if accent == choice {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(choice == .plainWhite ? .black : .white)
                }
            }
            .padding(4)
            .overlay(Circle().stroke(H2Theme.primaryText, lineWidth: accent == choice ? 2 : 0))
            .contentShape(Circle())
    }

    private func fill(_ choice: H2ThemeAccent) -> LinearGradient {
        let colors: [Color] = choice == .plainBlack ? [.black, .black] : choice == .plainWhite ? [.white, .white] : [choice.highlight, choice.primary]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    #if os(iOS)
    private func iconRow(_ title: String, _ choices: [AppIconChoice]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.l(title)).font(.caption.bold()).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(choices) { choice in
                        Button { pick(choice) } label: { iconTile(choice) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(icon == choice ? .isSelected : [])
                    }
                }
                .padding(3)
            }
            .frame(height: 100)
        }
    }

    private func iconTile(_ choice: AppIconChoice) -> some View {
        VStack(spacing: 5) {
            Image(choice.logo)
                .resizable()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(icon == choice ? store.activeAccent.primary : .clear, lineWidth: 2.5))
            Text(store.l(choice.title)).font(.caption2.weight(icon == choice ? .bold : .regular)).lineLimit(1)
        }
    }

    private func pick(_ choice: AppIconChoice) {
        guard choice != icon else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(choice == .classic ? nil : "AppIcon\(choice.rawValue.capitalized)")
                icon = choice
                iconFailed = false
            } catch { iconFailed = true }
        }
    }
    #endif
}
