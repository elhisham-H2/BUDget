#if canImport(FirebaseFirestore)
import Combine
import Foundation

/// Permanently deletes a profile's BUDget Cloud account. The budget on this device is kept.
///
/// The steps run in this order, and each one must succeed before the next starts:
/// check the password, stop syncing, delete every record and the account's root document,
/// delete the Firebase user, then forget this device's cloud copy and link.
@MainActor
final class CloudAccountDeletion: ObservableObject {
    enum Step: Int, CaseIterable, Comparable, Sendable {
        case checkPassword, stopSync, deleteRecords, deleteAccount, clearDevice

        /// Pass this through `AppDataStore.l(_:)` before showing it.
        var title: String {
            switch self {
            case .checkPassword: "Checking your password"
            case .stopSync: "Stopping sync"
            case .deleteRecords: "Deleting your budget from the cloud"
            case .deleteAccount: "Deleting your cloud account"
            case .clearDevice: "Removing the cloud copy from this device"
            }
        }

        static func < (lhs: Step, rhs: Step) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    enum Phase: Equatable {
        case ready
        case working(Step)
        /// Nothing after `step` ran. The message is in English; pass it through `AppDataStore.l(_:)`.
        case failed(Step, String)
        case finished
    }

    @Published private(set) var phase: Phase = .ready
    let profileID: UUID
    let account: CloudAccount
    private unowned let store: AppDataStore
    /// Set once the Firebase user is gone. A retry then only has the device step left.
    private var accountIsGone = false

    init(account: CloudAccount, store: AppDataStore) {
        self.account = account
        self.profileID = account.profileID
        self.store = store
        // Picks up a deletion that removed the user but didn't finish on this device.
        accountIsGone = store.cloudDeletionPending.contains(account.profileID) && !account.isSignedIn
    }

    var isWorking: Bool {
        if case .working = phase { true } else { false }
    }

    /// True when a signed-out profile must enter its email as well as its password.
    var needsEmail: Bool { !account.isSignedIn && !accountIsGone }

    /// Only the last step is left: the cloud account is already deleted.
    var onlyDeviceStepLeft: Bool { accountIsGone }

    func delete(email: String = "", password: String) async {
        guard !isWorking else { return }
        do {
            if !accountIsGone {
                try await run(.checkPassword) {
                    if self.account.isSignedIn {
                        try await self.account.confirmPassword(password)
                    } else {
                        try await self.account.signIn(email: email, password: password)
                    }
                }
                try await run(.stopSync) {
                    self.store.beginCloudDeletion(self.profileID)
                    CloudSyncController.shared.pause(self.profileID)
                }
                try await run(.deleteRecords) {
                    guard let userID = self.account.userID,
                          let database = CloudDatabase(profileID: self.profileID, userID: userID) else {
                        throw CloudUploadProblem.failed
                    }
                    try await database.deleteEverything()
                }
                try await run(.deleteAccount) {
                    try await self.account.deleteUser()
                    self.accountIsGone = true
                }
            }
            try await run(.clearDevice) {
                CloudSyncController.shared.pause(self.profileID)
                CloudSyncSession.eraseMemory(self.profileID)
                await CloudDatabase.eraseCache(profileID: self.profileID)
                self.store.endCloudDeletion(self.profileID)
                CloudSyncController.shared.refresh()
            }
            phase = .finished
        } catch {
            // `run` has already shown the problem.
        }
    }

    private func run(_ step: Step, _ work: () async throws -> Void) async throws {
        phase = .working(step)
        do {
            try await work()
        } catch {
            phase = .failed(step, Self.message(for: error, during: step))
            throw error
        }
    }

    static func message(for error: any Error, during step: Step) -> String {
        if let problem = error as? CloudAccount.Problem {
            if step == .checkPassword, problem == .badLogin {
                return "That password isn't right."
            }
            return problem.message
        }
        if let problem = error as? CloudUploadProblem { return problem.message }
        return CloudUploadProblem.failed.message
    }
}
#endif
