import Foundation
import UserNotifications
import LocalAuthentication

enum NotificationAndSecurityService {
    // MARK: - Biometric Authentication

    static func canUseBiometrics() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    static func authenticateUser(reason: String = "Unlock H² Finance") async -> Bool {
        let context = LAContext()
        var authError: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
            return true
        }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }

    // MARK: - Bill Due & Daily Reminder Notifications

    static func requestNotificationPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func scheduleBillReminders(for bills: [MonthlyBill]) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }

        // Remove old bill reminders cleanly
        let pending = await center.pendingNotificationRequests()
        let oldIds = pending.map { $0.identifier }.filter { $0.hasPrefix("h2_bill_") }
        center.removePendingNotificationRequests(withIdentifiers: oldIds)

        for bill in bills where !bill.isPaidThisMonth && bill.amount > 0 {
            let reminderDay = max(1, bill.dayOfMonth - 1)
            var components = DateComponents()
            components.day = reminderDay
            components.hour = 9
            components.minute = 0

            let content = UNMutableNotificationContent()
            content.title = "Upcoming Bill: \(bill.name)"
            content.body = "\(bill.netAmount.formattedCurrency) is due on day \(bill.dayOfMonth). Tap to mark paid in H² Finance."
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(
                identifier: "h2_bill_\(bill.id.uuidString)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    static func clearBillReminders() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let oldIds = pending.map { $0.identifier }.filter { $0.hasPrefix("h2_bill_") }
        center.removePendingNotificationRequests(withIdentifiers: oldIds)
    }
}
