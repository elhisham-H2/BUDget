import Foundation
import UserNotifications
import LocalAuthentication
import Security
import os

private let h2AuthLogger = Logger(subsystem: "ca.sheridancollege.BudgetApp", category: "Auth")

struct BiometricAuthOutcome: Sendable {
    let succeeded: Bool
    let isCanceled: Bool
    let failureMessage: String?
    /// True when the system refused to show UI because the app was not interactive yet (LAError.notInteractive, -1004).
    var needsInteractiveRetry: Bool = false
}

enum NotificationAndSecurityService {
    // MARK: - Biometric Authentication

    @MainActor
    private static var inFlightAuthTask: Task<BiometricAuthOutcome, Never>? = nil

    static func canUseBiometrics() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    static func biometryDisplayName() -> String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .opticID:
            return "Optic ID"
        default:
            return "Passcode"
        }
    }

    static func biometrySystemImage() -> String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        switch context.biometryType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .opticID:
            return "opticid"
        default:
            return "lock.shield.fill"
        }
    }

    static func authenticateUser(reason: String = "Unlock BUDget") async -> Bool {
        let outcome = await authenticateDetailed(reason: reason)
        return outcome.succeeded
    }

    @MainActor
    /// Face ID or Touch ID only. The iPhone passcode doesn't count, because others may know it.
    static func confirmFace(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        return (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) == true
    }

    static func authenticateDetailed(reason: String = "Unlock BUDget") async -> BiometricAuthOutcome {
        if let existingTask = inFlightAuthTask {
            return await existingTask.value
        }

        let task = Task<BiometricAuthOutcome, Never> { @MainActor in
            defer { inFlightAuthTask = nil }

            // Retry once if LocalAuthentication raises a transient systemCancel/appCancel
            // while UIKit/SwiftUI transitions between splash/background and active scene.
            for attempt in 0..<2 {
                let outcome = await performSingleEvaluation(reason: reason)
                if outcome.succeeded || outcome.isCanceled {
                    return outcome
                }
                if outcome.failureMessage == "__RETRY_SYSTEM_CANCEL__" {
                    if attempt == 0 {
                        try? await Task.sleep(for: .milliseconds(220))
                        continue
                    }
                    let name = biometryDisplayName()
                    return BiometricAuthOutcome(
                        succeeded: false,
                        isCanceled: false,
                        failureMessage: "\(name) was interrupted. Tap Use \(name) to try again."
                    )
                }
                return outcome
            }

            return BiometricAuthOutcome(
                succeeded: false,
                isCanceled: false,
                failureMessage: "Authentication failed. Please try again."
            )
        }

        inFlightAuthTask = task
        return await task.value
    }

    /// Prompts directly for the iPhone / device passcode, skipping Face ID / Touch ID when supported.
    static func authenticateWithDevicePasscode(reason: String = "Unlock BUDget") async -> BiometricAuthOutcome {
        if let existingTask = inFlightAuthTask {
            return await existingTask.value
        }

        let task = Task<BiometricAuthOutcome, Never> { @MainActor in
            defer { inFlightAuthTask = nil }
            return await performDevicePasscodeEvaluation(reason: reason)
        }

        inFlightAuthTask = task
        return await task.value
    }

    @MainActor
    private static func performDevicePasscodeEvaluation(reason: String) async -> BiometricAuthOutcome {
        let context = LAContext()
        context.localizedCancelTitle = H2L10n.t("Cancel")
        var authError: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
            let unavailableCode = (authError as? LAError)?.code
            if unavailableCode == .passcodeNotSet, !AppPIN.isSet {
                h2AuthLogger.notice("passcode eval: no passcode set, allowing entry")
                return BiometricAuthOutcome(succeeded: true, isCanceled: false, failureMessage: nil)
            }
            return BiometricAuthOutcome(
                succeeded: false,
                isCanceled: false,
                failureMessage: H2L10n.t("iPhone passcode is unavailable right now. Please try again."),
                needsInteractiveRetry: unavailableCode == .notInteractive
            )
        }

        #if os(iOS)
        var aclError: Unmanaged<CFError>?
        if let acl = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
            .devicePasscode,
            &aclError
        ) {
            h2AuthLogger.notice("evaluateAccessControl(.devicePasscode) starting reason=\(reason, privacy: .private)")
            let aclResult: (outcome: BiometricAuthOutcome, shouldFallbackToPolicy: Bool) = await withCheckedContinuation { continuation in
                context.evaluateAccessControl(acl, operation: .useItem, localizedReason: reason) { success, error in
                    if success {
                        h2AuthLogger.notice("evaluateAccessControl(.devicePasscode) succeeded=true")
                        continuation.resume(returning: (
                            BiometricAuthOutcome(succeeded: true, isCanceled: false, failureMessage: nil),
                            false
                        ))
                    } else {
                        let laCode = (error as? LAError)?.code
                        h2AuthLogger.error("evaluateAccessControl(.devicePasscode) failed laCode=\(String(describing: laCode?.rawValue), privacy: .public)")
                        switch laCode {
                        case .userCancel:
                            continuation.resume(returning: (
                                BiometricAuthOutcome(
                                    succeeded: false,
                                    isCanceled: true,
                                    failureMessage: H2L10n.t("Authentication canceled. Choose Face ID or iPhone passcode to try again.")
                                ),
                                false
                            ))
                        case .authenticationFailed:
                            continuation.resume(returning: (
                                BiometricAuthOutcome(
                                    succeeded: false,
                                    isCanceled: false,
                                    failureMessage: H2L10n.t("iPhone passcode verification failed. Please try again.")
                                ),
                                false
                            ))
                        case .notInteractive:
                            continuation.resume(returning: (
                                BiometricAuthOutcome(
                                    succeeded: false,
                                    isCanceled: false,
                                    failureMessage: H2L10n.t("Authentication was not ready. Please try again."),
                                    needsInteractiveRetry: true
                                ),
                                false
                            ))
                        case .systemCancel, .appCancel:
                            continuation.resume(returning: (
                                BiometricAuthOutcome(
                                    succeeded: false,
                                    isCanceled: false,
                                    failureMessage: H2L10n.t("Passcode prompt was interrupted. Please try again.")
                                ),
                                false
                            ))
                        default:
                            continuation.resume(returning: (
                                BiometricAuthOutcome(
                                    succeeded: false,
                                    isCanceled: false,
                                    failureMessage: error?.localizedDescription
                                ),
                                true
                            ))
                        }
                    }
                }
            }
            context.invalidate()
            if !aclResult.shouldFallbackToPolicy {
                return aclResult.outcome
            }
        }
        #endif

        return await performSingleEvaluation(reason: reason)
    }

    @MainActor
    private static func performSingleEvaluation(reason: String) async -> BiometricAuthOutcome {
        let context = LAContext()
        context.localizedCancelTitle = H2L10n.t("Cancel")
        #if os(iOS)
        context.localizedFallbackTitle = H2L10n.t("Open with iPhone Passcode")
        #endif
        var authError: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
            let unavailableCode = (authError as? LAError)?.code
            // Only a device with no passcode at all may skip the check. Any other error must keep the vault locked.
            if unavailableCode == .passcodeNotSet, !AppPIN.isSet {
                h2AuthLogger.notice("canEvaluatePolicy=false, no passcode set, allowing entry")
                return BiometricAuthOutcome(succeeded: true, isCanceled: false, failureMessage: nil)
            }
            h2AuthLogger.error("canEvaluatePolicy=false, denying entry. code=\(String(describing: unavailableCode?.rawValue), privacy: .public) error=\(String(describing: authError), privacy: .private)")
            return BiometricAuthOutcome(
                succeeded: false,
                isCanceled: false,
                failureMessage: "Authentication is unavailable right now. Please try again.",
                needsInteractiveRetry: unavailableCode == .notInteractive
            )
        }

        let biometryName = biometryDisplayName()
        h2AuthLogger.notice("evaluatePolicy starting biometry=\(biometryName, privacy: .public) reason=\(reason, privacy: .private)")
        defer { context.invalidate() }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, error in
                let outcome: BiometricAuthOutcome
                if success {
                    h2AuthLogger.notice("evaluatePolicy succeeded=true")
                    outcome = BiometricAuthOutcome(succeeded: true, isCanceled: false, failureMessage: nil)
                } else {
                    let laCode = (error as? LAError)?.code
                    h2AuthLogger.error("evaluatePolicy failed laCode=\(String(describing: laCode?.rawValue), privacy: .public) desc=\(String(describing: error?.localizedDescription), privacy: .private)")
                    switch laCode {
                    case .userCancel:
                        outcome = BiometricAuthOutcome(
                            succeeded: false,
                            isCanceled: true,
                            failureMessage: "Authentication canceled. Tap Use \(biometryName) to try again."
                        )
                    case .systemCancel, .appCancel:
                        outcome = BiometricAuthOutcome(
                            succeeded: false,
                            isCanceled: false,
                            failureMessage: "__RETRY_SYSTEM_CANCEL__"
                        )
                    case .notInteractive:
                        outcome = BiometricAuthOutcome(
                            succeeded: false,
                            isCanceled: false,
                            failureMessage: "\(biometryName) was not ready. Tap Use \(biometryName) to try again.",
                            needsInteractiveRetry: true
                        )
                    case .authenticationFailed:
                        outcome = BiometricAuthOutcome(
                            succeeded: false,
                            isCanceled: false,
                            failureMessage: "\(biometryName) did not recognize you. Tap Use \(biometryName) to try again."
                        )
                    case .biometryLockout:
                        outcome = BiometricAuthOutcome(
                            succeeded: false,
                            isCanceled: false,
                            failureMessage: "\(biometryName) is locked. Tap Use \(biometryName) to unlock with passcode."
                        )
                    default:
                        outcome = BiometricAuthOutcome(
                            succeeded: false,
                            isCanceled: false,
                            failureMessage: error?.localizedDescription ?? "Could not verify \(biometryName). Please try again."
                        )
                    }
                }
                continuation.resume(returning: outcome)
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
            content.body = "\(bill.netAmount.formattedCurrency) is due on day \(bill.dayOfMonth). Tap to mark paid in BUDget."
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tab/plan"]

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(
                identifier: "h2_bill_\(bill.id.uuidString)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    static let cardRemindersKey = "h2_card_due_reminders"

    /// Monthly reminders with the card's name but no amounts. False if notifications aren't allowed.
    static func scheduleCardReminders(for cards: [WalletCard], title: String, body: String) async -> Bool {
        guard await requestNotificationPermission() else { return false }
        await clearCardReminders()
        for card in cards {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = "\(card.nickname) \(body)"
            content.sound = .default
            content.userInfo = ["deepLink": "budgetapp://tab/cards"]
            let when = DateComponents(day: InterestCoach.reminderDay(dueDay: card.dueDayOfMonth), hour: 9)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "h2_card_\(card.id.uuidString)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            ))
        }
        return true
    }

    static func clearCardReminders() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("h2_card_") }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func clearBillReminders() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let oldIds = pending.map { $0.identifier }.filter { $0.hasPrefix("h2_bill_") }
        center.removePendingNotificationRequests(withIdentifiers: oldIds)
    }
}
