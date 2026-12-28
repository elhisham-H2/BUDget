#if canImport(FirebaseFirestore)
import Foundation

/// Signs in with a BUDget Cloud email on a device that doesn't have the account yet, & brings its budget over.
///
/// Accounts are saved on the device they were made on, so a username alone can't work anywhere else.
@MainActor
enum CloudArrival {
    enum Problem: Error, Equatable {
        case signIn(CloudAccount.Problem)
        case alreadyHere(username: String)
        case unreadable
        case notSetUp

        /// Pass this through `AppDataStore.l(_:)` before showing it.
        var message: String {
            switch self {
            case .signIn(let problem): problem.message
            case .alreadyHere: "This cloud account is already on this device. Sign in with this username:"
            case .unreadable: "That password is right, but your budget couldn't be reached. Check your internet and try again."
            case .notSetUp: "Something went wrong. Try again."
            }
        }
    }

    /// True for something like name@example.com, but not for a username typed as @name.
    static func isEmail(_ text: String) -> Bool {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".")
    }

    /// Makes a profile here only after the server accepts the password & the budget can be read.
    @discardableResult
    static func signIn(email: String, password: String, store: AppDataStore) async throws(Problem) -> UserAccountProfile {
        let id = UUID()
        guard let account = CloudAccount(profileID: id) else { throw .notSetUp }
        do { try await account.signIn(email: email, password: password) } catch { throw .signIn(error) }
        guard let userID = account.userID, let database = CloudDatabase(profileID: id, userID: userID) else {
            try? account.signOut()
            throw .notSetUp
        }
        // A cloud password never opens a profile that has its own password or 2-step check.
        if let known = store.profiles.first(where: { store.cloudLinks[$0.id] == userID }) {
            try? account.signOut()
            throw .alreadyHere(username: known.username)
        }
        let cloud: CloudContents
        do { cloud = try await database.contents() } catch {
            try? account.signOut()
            throw .unreadable
        }

        let address = account.email ?? email
        let name = String(address.prefix { $0 != "@" }).lowercased()
        let profile = store.createFreshAccount(
            id: id,
            displayName: cloud.displayName ?? name,
            username: AppDataStore.isReservedOwnerUsername(name) ? "\(name).cloud" : name,
            email: address,
            // Kept only as a hash on this device, so signing in here works offline too.
            password: password,
            role: .personal,
            avatarEmoji: "💜",
            currency: cloud.currency.map(SupportedCurrency.init(rawValue:)) ?? .cad,
            themeAccent: .royalPurple,
            // Starter categories would be added to the budget that's already in the cloud.
            includeStarterCategories: cloud.currency == nil
        )
        // An account with no budget yet uploads its first one from Settings.
        if cloud.currency != nil {
            CloudSyncSession.eraseMemory(id)
            store.cloudLinks[id] = userID
            CloudSyncController.shared.refresh()
        }
        return profile
    }
}
#endif
