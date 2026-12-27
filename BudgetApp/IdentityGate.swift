import Combine
import LocalAuthentication
import SwiftUI

/// Checks it's really you before a sensitive change: Face ID or the iPhone passcode first,
/// then the account password if that isn't available or doesn't work.
@MainActor
final class IdentityGate: ObservableObject {
    @Published fileprivate var isAskingForPassword = false
    @Published fileprivate var reason = ""
    @Published var failure: String?
    private var action: (() -> Void)?
    private var profile: UserAccountProfile?

    /// Checks the signed-in account unless another one is given.
    func run(_ reason: String, store: AppDataStore, profile: UserAccountProfile? = nil, action: @escaping () -> Void) {
        self.profile = profile ?? store.activeProfile
        failure = nil
        self.reason = reason
        let hasPassword = self.profile?.passwordHash.isEmpty == false
        guard NotificationAndSecurityService.hasDevicePasscode else {
            // Without an iPhone passcode or an account password there is nothing to check against.
            if hasPassword { ask(action) } else { action() }
            return
        }
        Task {
            let result = await NotificationAndSecurityService.authenticateDetailed(reason: reason)
            if result.succeeded {
                action()
            } else if hasPassword {
                ask(action)
            } else {
                failure = store.l("Not changed, because it couldn't confirm it's you.")
            }
        }
    }

    private func ask(_ action: @escaping () -> Void) {
        self.action = action
        isAskingForPassword = true
    }

    fileprivate func submit(_ password: String, store: AppDataStore) {
        defer { action = nil }
        guard let profile else { return }
        switch store.confirmPassword(password, for: profile) {
        case .success: action?()
        case .failure(let error): failure = error.localizedDescription
        }
    }

    fileprivate func cancel() {
        action = nil
    }
}

private struct IdentityGateModifier: ViewModifier {
    @ObservedObject var gate: IdentityGate
    @EnvironmentObject var store: AppDataStore
    @State private var password = ""

    func body(content: Content) -> some View {
        content
            .alert(store.l("Enter your account password"), isPresented: $gate.isAskingForPassword) {
                SecureField(store.l("Account password"), text: $password)
                Button(store.l("Confirm")) {
                    let entered = password
                    password = ""
                    gate.submit(entered, store: store)
                }
                Button(store.l("Cancel"), role: .cancel) {
                    password = ""
                    gate.cancel()
                }
            } message: {
                Text(gate.reason)
            }
            .alert(
                store.l("Nothing Was Changed"),
                isPresented: Binding(get: { gate.failure != nil }, set: { if !$0 { gate.failure = nil } })
            ) {
                Button(store.l("OK"), role: .cancel) {}
            } message: {
                Text(gate.failure ?? "")
            }
    }
}

extension View {
    func identityGate(_ gate: IdentityGate) -> some View {
        modifier(IdentityGateModifier(gate: gate))
    }
}

extension NotificationAndSecurityService {
    static var hasDevicePasscode: Bool {
        var error: NSError?
        let context = LAContext()
        defer { context.invalidate() }
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) { return true }
        return (error as? LAError)?.code != .passcodeNotSet
    }
}

extension AppDataStore {
    enum PasswordCheckError: LocalizedError, Equatable {
        case wrongPassword
        case lockedOut(until: Date)

        var errorDescription: String? {
            switch self {
            case .wrongPassword: return "That password is incorrect."
            case .lockedOut(let until): return "Too many tries. Try again at \(until.formatted(date: .omitted, time: .shortened))."
            }
        }
    }

    /// Turning the app lock on or off is recorded in the security log.
    func setBiometricLock(_ isOn: Bool) {
        guard isOn != isBiometricLockEnabled else { return }
        isBiometricLockEnabled = isOn
        if let activeProfileId { logSecurityEvent(isOn ? .appLockEnabled : .appLockDisabled, accountId: activeProfileId) }
    }
}
