import Foundation

/// A developer can put a private `own-start.json` in their own build to fill in their timetable & business once.
/// The file is never in the repository, so nobody else's app has it.
enum OwnStart {
    struct Saved: Decodable {
        struct Business: Decodable { var name: String, handle: String, link: String }
        var classes: [ClassTime]?
        var termStart: String?, termEnd: String?
        var business: Business?
        /// Minutes after midnight. Turns on the Apple Watch reminders.
        var bedtime: Int?
        /// A theme by name, set once.
        var theme: String?
    }
    private static let doneKey = "h2_own_start_done_v1"

    static func fill(_ account: UUID?, _ store: AppDataStore) {
        guard let account, let url = Bundle.main.url(forResource: "own-start", withExtension: "json"),
              let saved = (try? Data(contentsOf: url)).flatMap({ try? JSONDecoder().decode(Saved.self, from: $0) }) else { return }
        if let theme = saved.theme.flatMap(H2ThemeAccent.init(rawValue:)), !UserDefaults.standard.bool(forKey: "h2_own_theme_done_v1") {
            UserDefaults.standard.set(true, forKey: "h2_own_theme_done_v1")
            // Buddy goes back to the colour of the app icon, since the New Year one is gold.
            UserDefaults.standard.set(false, forKey: SeasonLook.outfitKey)
            store.updateActiveProfileSettings(themeAccent: theme)
        }
        if let bedtime = saved.bedtime, UserDefaults.standard.object(forKey: Bedtime.onKey) == nil {
            UserDefaults.standard.set(bedtime, forKey: Bedtime.timeKey)
            UserDefaults.standard.set(true, forKey: Bedtime.onKey)
            Task { await Bedtime.refresh() }
        }
        guard UserDefaults.standard.string(forKey: doneKey) == nil else { return }
        UserDefaults.standard.set(account.uuidString, forKey: doneKey)
        // Never replaces anything that's already there.
        if let classes = saved.classes, ListKeeper.shared.lists.classes?.isEmpty ?? true {
            ListKeeper.shared.change { lists in
                lists.classes = classes
                func day(_ text: String?) -> Date? { DataReader.day(text, isDayFirst: false, calendar: .current) }
                (lists.termStart, lists.termEnd) = (lists.termStart ?? day(saved.termStart), lists.termEnd ?? day(saved.termEnd))
            }
        }
        if let mine = saved.business, BusinessKeeper.shared.data.handle.isEmpty {
            BusinessKeeper.shared.change { ($0.name, $0.handle, $0.link) = (mine.name, mine.handle, mine.link) }
        }
    }
}
