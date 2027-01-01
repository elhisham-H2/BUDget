#if canImport(WidgetKit)
import WidgetKit
#endif
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app icons to pick from. The same names & pictures are used on the web & Android.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case classic, lavender, violet, amethyst, orchid, magenta, bubblegum, rose, cherry, ruby, burgundy, coral, peach, sunset, orange, amber, gold, lemon, lime, olive, emerald, forest, mint, teal, turquoise, cyan, sky, ocean, sapphire, navy, midnight, slate, bronze, chocolate, cream, black, white, rainbow, cottoncandy, aurora
    case newyear, threekings, lunarnewyear, blackhistory, valentines, familyday, carnival, womensday, holi, stpatricks, nowruz, spring, ramadan, eid, eidaladha, easter, passover, purim, cherryblossom, mahavir, vaisakhi, songkran, earthday, vesak, mothersday, victoriaday, fathersday, graduation, juneteenth, pride, summer, canadaday, independenceday, islamicnewyear, mawlid, rakshabandhan, onam, labourday, backtoschool, roshhashanah, midautumn, navratri, autumn, diwali, thanksgiving, halloween, dayofthedead, hanukkah, winter, solstice, christmas, boxingday, kwanzaa, newyearseve, birthday

    static let key = "appIcon"
    static var current: AppIconChoice { UserDefaults.standard.string(forKey: key).flatMap(AppIconChoice.init) ?? .classic }

    var id: String { rawValue }
    var logo: String { self == .classic ? "AppLogo" : "Logo\(rawValue.capitalized)" }
    /// Buddy on his own, without the background.
    var buddy: String { "Buddy\(rawValue.capitalized)" }
    static let holidays = allCases.filter { $0.isHoliday }
    static let colours = allCases.filter { !$0.isHoliday }
    var isHoliday: Bool {
        switch self {
        case .classic, .lavender, .violet, .amethyst, .orchid, .magenta, .bubblegum, .rose, .cherry, .ruby, .burgundy, .coral, .peach, .sunset, .orange, .amber, .gold, .lemon, .lime, .olive, .emerald, .forest, .mint, .teal, .turquoise, .cyan, .sky, .ocean, .sapphire, .navy, .midnight, .slate, .bronze, .chocolate, .cream, .black, .white, .rainbow, .cottoncandy, .aurora: return false
        default: return true
        }
    }
    var title: String {
        switch self {
        case .classic: return "Royal Purple"
        case .lavender: return "Lavender"
        case .violet: return "Violet"
        case .amethyst: return "Amethyst Glow"
        case .orchid: return "Orchid"
        case .magenta: return "Magenta"
        case .bubblegum: return "Bubblegum"
        case .rose: return "Rose Pink"
        case .cherry: return "Cherry"
        case .ruby: return "Ruby Red"
        case .burgundy: return "Burgundy"
        case .coral: return "Coral"
        case .peach: return "Peach"
        case .sunset: return "Sunset Orange"
        case .orange: return "Bright Orange"
        case .amber: return "Amber"
        case .gold: return "Gold"
        case .lemon: return "Lemon"
        case .lime: return "Lime"
        case .olive: return "Olive"
        case .emerald: return "Obsidian Emerald"
        case .forest: return "Forest"
        case .mint: return "Mint"
        case .teal: return "Deep Teal"
        case .turquoise: return "Turquoise"
        case .cyan: return "Cyan"
        case .sky: return "Sky Blue"
        case .ocean: return "Ocean Blue"
        case .sapphire: return "Sapphire"
        case .navy: return "Navy"
        case .midnight: return "Midnight Violet"
        case .slate: return "Slate"
        case .bronze: return "Bronze"
        case .chocolate: return "Chocolate"
        case .cream: return "Cream"
        case .black: return "Plain Black"
        case .white: return "Plain White"
        case .rainbow: return "Rainbow"
        case .cottoncandy: return "Cotton Candy"
        case .aurora: return "Aurora"
        case .newyear: return "New Year"
        case .threekings: return "Three Kings Day"
        case .lunarnewyear: return "Lunar New Year"
        case .blackhistory: return "Black History Month"
        case .valentines: return "Valentine's Day"
        case .familyday: return "Family Day"
        case .carnival: return "Carnival & Mardi Gras"
        case .womensday: return "International Women's Day"
        case .holi: return "Holi"
        case .stpatricks: return "St. Patrick's Day"
        case .nowruz: return "Nowruz"
        case .spring: return "First Day of Spring"
        case .ramadan: return "Ramadan"
        case .eid: return "Eid al-Fitr"
        case .eidaladha: return "Eid al-Adha"
        case .easter: return "Easter"
        case .passover: return "Passover"
        case .purim: return "Purim"
        case .cherryblossom: return "Cherry Blossom"
        case .mahavir: return "Mahavir Jayanti"
        case .vaisakhi: return "Vaisakhi"
        case .songkran: return "Songkran"
        case .earthday: return "Earth Day"
        case .vesak: return "Vesak"
        case .mothersday: return "Mother's Day"
        case .victoriaday: return "Victoria Day"
        case .fathersday: return "Father's Day"
        case .graduation: return "Graduation"
        case .juneteenth: return "Juneteenth"
        case .pride: return "Pride"
        case .summer: return "First Day of Summer"
        case .canadaday: return "Canada Day"
        case .independenceday: return "Independence Day (US)"
        case .islamicnewyear: return "Islamic New Year"
        case .mawlid: return "Mawlid"
        case .rakshabandhan: return "Raksha Bandhan"
        case .onam: return "Onam"
        case .labourday: return "Labour Day"
        case .backtoschool: return "Back to School"
        case .roshhashanah: return "Rosh Hashanah"
        case .midautumn: return "Mid-Autumn Festival"
        case .navratri: return "Navratri"
        case .autumn: return "First Day of Autumn"
        case .diwali: return "Diwali"
        case .thanksgiving: return "Thanksgiving"
        case .halloween: return "Halloween"
        case .dayofthedead: return "Day of the Dead"
        case .hanukkah: return "Hanukkah"
        case .winter: return "First Day of Winter"
        case .solstice: return "Winter Solstice"
        case .christmas: return "Christmas"
        case .boxingday: return "Boxing Day"
        case .kwanzaa: return "Kwanzaa"
        case .newyearseve: return "New Year's Eve"
        case .birthday: return "Birthday"
        }
    }
}

/// Pick a colour for the whole app & a Home Screen icon.
struct LookSection: View {
    @EnvironmentObject private var store: AppDataStore
    @Binding var accent: H2ThemeAccent
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic
    @AppStorage(MomentWorld.colourfulKey) private var isColourful = false
    @AppStorage(BudCoinStyle.key) private var budCoinStyle = BudCoinStyle.bronzeCoin
    @State private var iconFailed = false
    @State private var showingAllIcons = false

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Colour")).font(.system(.subheadline, design: .rounded, weight: .bold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 8)], spacing: 8) {
                    ForEach(H2ThemeAccent.allCases) { choice in
                        Button {
                            H2Haptic.selection()
                            accent = choice
                        } label: { swatch(choice) }
                            .buttonStyle(.h2Press)
                            .accessibilityLabel(store.l(choice.rawValue))
                            .accessibilityAddTraits(accent == choice ? .isSelected : [])
                    }
                }
                Text(store.l(accent.rawValue)).font(.caption).foregroundStyle(.secondary)
                if accent.colorScheme != nil {
                    Text(store.l(accent.isOnBlack ? "This one always uses dark mode." : "Plain White always uses light mode."))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Toggle(store.l("Colours that follow my day"), isOn: $isColourful)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                }
                HStack(spacing: 10) {
                    BudCoinBadge(size: 22)
                    Text(store.l("Bud Style"))
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    Spacer()
                    Picker(store.l("Bud Coin Style"), selection: $budCoinStyle) {
                        ForEach(BudCoinStyle.allCases) { style in
                            Text(store.l(style.shortLabel)).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 225)
                }

                NavigationLink {
                    WidgetStudioView()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.3.group.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .frame(width: 26, height: 26)
                            .background(store.activeAccent.primary.opacity(0.16), in: .rect(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l("Widget Studio"))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)
                            Text(store.l("Customize widget themes, Apple layouts, Activity numbers & Watch"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(.vertical, 4)

            #if os(iOS)
            if UIApplication.shared.supportsAlternateIcons {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("App Icon")).font(.system(.subheadline, design: .rounded, weight: .bold))
                    iconRow("Colours", AppIconChoice.colours)
                    iconRow("Holidays", AppIconChoice.holidays)
                    Button(store.l("See All Icons")) { showingAllIcons = true }
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .buttonStyle(.borderless)
                    if iconFailed { Text(store.l("The icon couldn't be changed. Try again.")).font(.caption).foregroundStyle(.red) }
                }
                .padding(.vertical, 4)
                .sheet(isPresented: $showingAllIcons) { allIcons.h2Sheet(store) }
            }
            #endif
        } header: {
            Text(store.l("Colours & App Icon"))
        }
        .onChange(of: budCoinStyle) { _, newStyle in
            H2Haptic.selection()
            BudgetSharedBridge.setBudCoinStyle(newStyle.rawValue)
            NSUbiquitousKeyValueStore.default.set(newStyle.rawValue, forKey: BudgetSharedConstants.budCoinStyleKey)
            NSUbiquitousKeyValueStore.default.synchronize()
            store.syncExternalSurfaces()
            store.broadcastCrossDeviceSync()
        }
        .onChange(of: accent) { _, _ in
            store.syncExternalSurfaces()
            store.broadcastCrossDeviceSync()
        }
        .onChange(of: isColourful) { _, _ in
            H2Haptic.soft(0.65)
            store.syncExternalSurfaces()
            store.broadcastCrossDeviceSync()
        }
    }

    private func swatch(_ choice: H2ThemeAccent) -> some View {
        Circle()
            .fill(fill(choice))
            .frame(width: 52, height: 52)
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
        let colors: [Color] = choice == .plainBlack ? [.black, .black] : choice == .plainWhite ? [.white, .white] : choice == .blackPurple ? [.black, choice.primary] : [choice.highlight, choice.primary]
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

    /// Every icon in one place, so nobody has to swipe through a long row.
    private var allIcons: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    iconGrid("Colours", AppIconChoice.colours)
                    iconGrid("Holidays", AppIconChoice.holidays)
                    if iconFailed { Text(store.l("The icon couldn't be changed. Try again.")).font(.caption).foregroundStyle(.red) }
                }
                .padding()
            }
            .background(H2Theme.obsidianBlack)
            .navigationTitle(store.l("App Icon"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { showingAllIcons = false } }
            }
        }
    }

    private func iconGrid(_ title: String, _ choices: [AppIconChoice]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.l(title)).font(.system(.headline, design: .rounded)).foregroundStyle(H2Theme.primaryText)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10, alignment: .top)], spacing: 16) {
                ForEach(choices) { choice in
                    Button { pick(choice) } label: { iconTile(choice) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(icon == choice ? .isSelected : [])
                }
            }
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
                try await UIApplication.shared.setAlternateIconName(choice == .classic ? nil : "BuddyIcon\(choice.rawValue.capitalized)")
                icon = choice
                iconFailed = false
                let resolvedOutfit = SeasonLook.outfit(choice)
                BudgetSharedBridge.setBuddyOutfitRaw(resolvedOutfit.rawValue)
                SharedBuddy.save(resolvedOutfit.buddy, hasLightFace: resolvedOutfit == .white)
                NSUbiquitousKeyValueStore.default.set(choice.rawValue, forKey: BudgetSharedConstants.buddyOutfitKey)
                NSUbiquitousKeyValueStore.default.synchronize()
                store.syncExternalSurfaces()
                store.broadcastCrossDeviceSync()
            } catch { iconFailed = true }
        }
    }
    #endif
}
