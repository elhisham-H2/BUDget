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
}
