import SwiftUI

/// A 6-digit PIN that opens BUDget, for people who'd rather not use Face ID or Touch ID.
/// Only a salted, one-way hash is stored, in this device's Keychain.
@MainActor
struct PINLock {
    private let account: String
    /// Wrong PINs use the same escalating lockout as wrong passwords.
    private let throttleID: UUID

    /// Opens BUDget.
    static let app = PINLock(account: "app-pin", throttleID: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!)
    /// Opens the driver's licence, passport & ID, after the vault itself is open.
    static let documents = PINLock(account: "documents-pin", throttleID: UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!)

    private struct Stored: Codable { var salt: String; var hash: String }

    var isSet: Bool { PrivateKeychain.read(account) != nil }

    @discardableResult
    func set(_ pin: String, defaults: UserDefaults = .standard) -> Bool {
        guard !AppPIN.isTooSimple(pin) else { return false }
        let salt = UUID().uuidString
        guard let data = try? JSONEncoder().encode(Stored(salt: salt, hash: PasswordHasher.hash(pin, salt: salt))),
              PrivateKeychain.write(data, account) else { return false }
        SignInThrottle().save(for: throttleID, defaults: defaults)
        return true
    }

    func remove(defaults: UserDefaults = .standard) {
        PrivateKeychain.delete(account)
        SignInThrottle().save(for: throttleID, defaults: defaults)
    }

    func check(_ pin: String, now: Date = Date(), defaults: UserDefaults = .standard) -> AppPIN.Outcome {
        var throttle = SignInThrottle.load(for: throttleID, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }
        guard let data = PrivateKeychain.read(account), let stored = try? JSONDecoder().decode(Stored.self, from: data),
              PasswordHasher.verify(pin, salt: stored.salt, stored: stored.hash) else {
            throttle.recordFailure(now: now)
            throttle.save(for: throttleID, defaults: defaults)
            if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }
            return .wrong(remaining: throttle.remainingFreeAttempts)
        }
        SignInThrottle().save(for: throttleID, defaults: defaults)
        return .success
    }
}

/// The PIN that opens the app.
@MainActor
enum AppPIN {
    static let length = 6

    enum Outcome: Equatable { case success, wrong(remaining: Int), lockedOut(until: Date) }

    static var isSet: Bool { PINLock.app.isSet }
    static func remove() { PINLock.app.remove() }

    /// 000000, 123456, 654321 & the like are the first ones anyone tries.
    static func isTooSimple(_ pin: String) -> Bool {
        let digits = pin.compactMap(\.wholeNumberValue)
        guard digits.count == length else { return true }
        let steps = Set(zip(digits.dropFirst(), digits).map { $0 - $1 })
        return steps == [0] || steps == [1] || steps == [-1]
    }
}

/// Six dots & a number pad.
struct PINPad: View {
    @EnvironmentObject var store: AppDataStore
    @Binding var pin: String
    var onComplete: (String) -> Void

    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 14) {
                ForEach(0..<AppPIN.length, id: \.self) { index in
                    Circle()
                        .fill(index < pin.count ? store.activeAccent.inkHighlight : Color.clear)
                        .stroke(store.activeAccent.inkHighlight, lineWidth: 1.5)
                        .frame(width: 13, height: 13)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(store.l("PIN"))
            .accessibilityValue("\(pin.count) / \(AppPIN.length)")

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(74), spacing: 18), count: 3), spacing: 12) {
                ForEach(keys, id: \.self) { key in
                    if key.isEmpty {
                        Color.clear.frame(width: 70, height: 70)
                    } else {
                        Button { press(key) } label: {
                            Text(key)
                                .font(.system(size: 27, weight: .semibold, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
                                .frame(width: 70, height: 70)
                                .background(H2Theme.obsidianElevated, in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(key == "⌫" ? store.l("Delete") : key)
                    }
                }
            }
        }
        // Number pads run left to right in Arabic too.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func press(_ key: String) {
        if key == "⌫" {
            if !pin.isEmpty { pin.removeLast() }
        } else if pin.count < AppPIN.length {
            pin += key
            if pin.count == AppPIN.length { onComplete(pin) }
        }
    }
}

struct PINUnlockView: View {
    @EnvironmentObject var store: AppDataStore
    var lock = PINLock.app
    var forgotTitle = "Forgot PIN? Use the device passcode"
    var onUnlock: () -> Void
    var onForgot: () -> Void

    @State private var pin = ""
    @State private var message: String?

    var body: some View {
        VStack(spacing: 18) {
            Text(store.l("Enter your PIN"))
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(H2Theme.primaryText)
            PINPad(pin: $pin, onComplete: check)
            if let message {
                Text(message).font(.caption.weight(.medium)).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            if NotificationAndSecurityService.hasDevicePasscode {
                Button(store.l(forgotTitle), action: onForgot)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func check(_ entered: String) {
        switch lock.check(entered) {
        case .success:
            message = nil
            onUnlock()
        case .wrong(let remaining):
            message = "\(store.l("Wrong PIN. Tries left:")) \(remaining)"
        case .lockedOut(let until):
            message = SignInOutcome.lockedOut(until: until).message
        }
        pin = ""
    }
}

struct PINSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var lock = PINLock.app
    var title = "BUDget PIN"
    var onSaved: () -> Void

    @State private var pin = ""
    @State private var first: String?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(store.l(first == nil ? "Choose a 6-digit PIN" : "Enter it again"))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)
                PINPad(pin: $pin, onComplete: next)
                Text(message ?? store.l("Avoid birthdays and patterns like 123456."))
                    .font(.caption)
                    .foregroundStyle(message == nil ? Color.secondary : Color.red)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l(title))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } } }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func next(_ entered: String) {
        pin = ""
        guard let chosen = first else {
            if AppPIN.isTooSimple(entered) {
                message = store.l("That PIN is too easy to guess.")
            } else {
                first = entered
                message = nil
            }
            return
        }
        guard chosen == entered else {
            first = nil
            message = store.l("The PINs didn't match. Try again.")
            return
        }
        if lock.set(entered) {
            onSaved()
            dismiss()
        } else {
            first = nil
            message = store.l("The PIN couldn't be saved. Try again.")
        }
    }
}
