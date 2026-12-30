import SwiftUI
import UserNotifications
#if os(iOS)
import UIKit
#endif

/// One small buzz for each outcome, so it feels the same everywhere.
@MainActor
enum H2Haptic {
    static func success() { notify(0) }
    static func failure() { notify(2) }
    static func tap(_ strength: Double = 0.7) {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: strength)
        #endif
    }
    static func bead() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.8)
        #endif
    }
    private static func notify(_ kind: Int) {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(kind == 0 ? .success : .error)
        #endif
    }
}

/// If BUDget is closed halfway through typing a purchase, a quiet reminder comes a little later.
enum UnsavedReminder {
    private static let id = "h2_unsaved_purchase"
    static func set(title: String, amount: String) {
        let content = UNMutableNotificationContent()
        content.title = H2L10n.t("You didn't save that yet", language: H2L10n.currentLanguage)
        content.body = H2L10n.t("Open BUDget to finish logging it.", language: H2L10n.currentLanguage)
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 180, repeats: false)))
    }
    static func clear() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}
