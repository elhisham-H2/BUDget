import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

/// What the app tells the widgets: the Buddy that's picked & the next thing on the calendar.
enum SharedBuddy {
    static let eventKey = "h2_widget_event_v1"
    static let lightFaceKey = "h2_widget_light_face_v1"
    private static var defaults: UserDefaults { UserDefaults(suiteName: BudgetSharedConstants.appGroupID) ?? .standard }
    private static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: BudgetSharedConstants.appGroupID)?.appending(path: "buddy.png")
    }

    /// The picture is copied over, since a widget can't open the app's own pictures.
    static func save(_ name: String, hasLightFace: Bool) {
        guard let file else { return }
        #if canImport(UIKit)
        let data = UIImage(named: name)?.pngData()
        #else
        let data = NSImage(named: name)?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
        #endif
        guard let data, data != (try? Data(contentsOf: file)) else { return }
        try? data.write(to: file, options: .atomic)
        defaults.set(hasLightFace, forKey: lightFaceKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static var hasLightFace: Bool { defaults.bool(forKey: lightFaceKey) }
    static var picture: Image {
        #if canImport(UIKit)
        if let file, let image = UIImage(contentsOfFile: file.path) { return Image(uiImage: image) }
        #elseif canImport(AppKit)
        if let file, let image = NSImage(contentsOf: file) { return Image(nsImage: image) }
        #endif
        return Image("BuddyClassic")
    }

    // MARK: Growing & the weather

    static let growthKey = "h2_widget_growth_v1", weatherKey = "h2_widget_weather_v1", listsKey = "h2_widget_lists_v1"
    static var growth: Int { defaults.object(forKey: growthKey) as? Int ?? 1 }
    static func save(growth: Int) {
        guard defaults.object(forKey: growthKey) as? Int != growth else { return }
        defaults.set(growth, forKey: growthKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// "rain", "snow", "sun", "cold" or nothing, with the time it was checked.
    static func save(weather: String) { defaults.set(["is": weather, "at": Date().timeIntervalSince1970], forKey: weatherKey) }
    /// Three hours is about how long a forecast like that stays true.
    static func weather(at date: Date) -> String? {
        guard let saved = defaults.dictionary(forKey: weatherKey), let at = saved["at"] as? Double, abs(date.timeIntervalSince1970 - at) < 3 * 3_600 else { return nil }
        return saved["is"] as? String
    }

    /// To-dos, the shopping list & what expires next, already put into words.
    static func save(lists: [[String: Any]]) {
        guard !((defaults.array(forKey: listsKey) ?? []) as NSArray).isEqual(lists as NSArray) else { return }
        defaults.set(lists, forKey: listsKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadTimelines(ofKind: "ListsWidget")
        #endif
    }
    static let classesKey = "h2_widget_classes_v1", bodyKey = "h2_widget_body_v1"
    static func save(classes: [[String: Any]], from: Date?, until: Date?) {
        let new: [String: Any] = ["week": classes, "from": from?.timeIntervalSince1970 ?? 0, "until": until?.timeIntervalSince1970 ?? 0]
        guard !NSDictionary(dictionary: defaults.dictionary(forKey: classesKey) ?? [:]).isEqual(to: new) else { return }
        defaults.set(new, forKey: classesKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadTimelines(ofKind: "ClassesWidget")
        #endif
    }
    static var classes: [String: Any] { defaults.dictionary(forKey: classesKey) ?? [:] }

    /// Only when someone asks for the widget. `nil` clears it.
    static func save(body: [String: Any]?) {
        defaults.set(body, forKey: bodyKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadTimelines(ofKind: "BodyWidget")
        #endif
    }
    static var body: [String: Any]? { defaults.dictionary(forKey: bodyKey) }
    static var lists: [[String: Any]] { defaults.array(forKey: listsKey) as? [[String: Any]] ?? [] }

    static func save(event: (title: String, start: Date, leave: Date?)?) {
        let new: [String: Any]? = event.map { ["title": $0.title, "start": $0.start.timeIntervalSince1970, "leave": ($0.leave ?? $0.start).timeIntervalSince1970, "drives": $0.leave != nil] }
        let old = defaults.dictionary(forKey: eventKey)
        guard !NSDictionary(dictionary: old ?? [:]).isEqual(to: new ?? [:]) else { return }
        defaults.set(new, forKey: eventKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadTimelines(ofKind: "NetBalanceOverviewWidget")
        #endif
    }

    static var event: (title: String, start: Date, leave: Date, drives: Bool)? {
        guard let saved = defaults.dictionary(forKey: eventKey), let title = saved["title"] as? String, let start = saved["start"] as? Double, let leave = saved["leave"] as? Double else { return nil }
        return (title, Date(timeIntervalSince1970: start), Date(timeIntervalSince1970: leave), saved["drives"] as? Bool ?? false)
    }

    static func savePrayerProgress(done: Int, streak: Int, hijri: String, day: Date = Date()) {
        let new: [String: Any] = [
            "day": Calendar.current.startOfDay(for: day).timeIntervalSince1970,
            "done": min(5, max(0, done)),
            "streak": max(0, streak),
            "hijri": hijri
        ]
        let old = defaults.dictionary(forKey: BudgetSharedConstants.prayerProgressKey) ?? [:]
        guard !NSDictionary(dictionary: old).isEqual(to: new) else { return }
        defaults.set(new, forKey: BudgetSharedConstants.prayerProgressKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadTimelines(ofKind: "PrayerTimesWidget")
        #endif
    }

    static func clearPrayerProgress() {
        guard defaults.object(forKey: BudgetSharedConstants.prayerProgressKey) != nil else { return }
        defaults.removeObject(forKey: BudgetSharedConstants.prayerProgressKey)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadTimelines(ofKind: "PrayerTimesWidget")
        #endif
    }

    static func prayerProgress(on date: Date = Date(), calendar: Calendar = .current) -> (done: Int, streak: Int, hijri: String)? {
        guard let saved = defaults.dictionary(forKey: BudgetSharedConstants.prayerProgressKey) else { return nil }
        let savedDay = (saved["day"] as? Double).map { Date(timeIntervalSince1970: $0) }
        let isToday = savedDay.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let done = isToday ? (saved["done"] as? Int ?? 0) : 0
        let streak = saved["streak"] as? Int ?? 0
        let hijri = saved["hijri"] as? String ?? ""
        return (done, streak, hijri)
    }
}
