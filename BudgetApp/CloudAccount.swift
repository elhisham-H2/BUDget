import Combine
import FirebaseAuth
import FirebaseCore
import Foundation

/// Which BUDget Cloud this build talks to, if any.
nonisolated enum CloudConfiguration {
    /// Uses the test server on this Mac. Debug builds only: set `BUDGET_CLOUD_EMULATOR=1` in the scheme's environment.
    static var usesLocalTestServer: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["BUDGET_CLOUD_EMULATOR"] == "1"
        #else
        false
        #endif
    }

    /// `nil` hides everything to do with the cloud. The live project needs `GoogleService-Info.plist` in the app.
    static var options: FirebaseOptions? {
        if usesLocalTestServer {
            // Placeholder values in the format the SDK expects. The test server accepts any key.
            let options = FirebaseOptions(googleAppID: "1:123456789012:ios:0123456789abcdef", gcmSenderID: "123456789012")
            options.apiKey = "A" + String(repeating: "0", count: 38)
            options.projectID = "demo-budget"
            return options
        }
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") else { return nil }
        return FirebaseOptions(contentsOfFile: path)
    }

    static var isAvailable: Bool { options != nil }

    /// Each local profile has its own Firebase app, so its sign-in and data stay separate.
    @MainActor static func app(for profileID: UUID) -> FirebaseApp? {
        let name = "profile-\(profileID.uuidString.lowercased())"
        if let app = FirebaseApp.app(name: name) { return app }
        guard let options else { return nil }
        FirebaseApp.configure(name: name, options: options)
        return FirebaseApp.app(name: name)
    }
}

/// The BUDget Cloud sign-in for one local profile.
///
/// Every local profile has its own Firebase session, so people sharing a device never see each
/// other's cloud account. This is separate from the profile's own password, which never leaves the device.
@MainActor
final class CloudAccount: ObservableObject {
    enum Problem: Error, Equatable {
        case badLogin, badEmail, emailUsed, weakPassword, offline, tooManyTries, failed

        init(_ error: any Error) {
            guard (error as NSError).domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: (error as NSError).code) else {
                self = .failed
                return
            }
            switch code {
            case .invalidCredential, .wrongPassword, .userNotFound: self = .badLogin
            case .invalidEmail, .missingEmail: self = .badEmail
            case .emailAlreadyInUse: self = .emailUsed
            case .weakPassword: self = .weakPassword
            case .networkError: self = .offline
            case .tooManyRequests: self = .tooManyTries
            default: self = .failed
            }
        }

        /// Pass this through `AppDataStore.l(_:)` before showing it.
        var message: String {
            switch self {
            case .badLogin: "That email or password isn't right."
            case .badEmail: "Enter a full email address, such as name@example.com."
            case .emailUsed: "That email already has an account. Sign in instead."
            case .weakPassword: "Use at least 10 characters."
            case .offline: "No connection. Check your internet and try again."
            case .tooManyTries: "Too many tries. Wait a few minutes."
            case .failed: "Something went wrong. Try again."
            }
        }
    }

    static let minimumPasswordLength = 10

    @Published private(set) var userID: String?
    @Published private(set) var email: String?
    var isSignedIn: Bool { userID != nil }

    let profileID: UUID
    private let auth: Auth
    private var listener: AuthStateDidChangeListenerHandle?

    /// Returns `nil` when this build isn't set up for the cloud.
    init?(profileID: UUID) {
        guard let auth = Self.auth(for: profileID) else { return nil }
        self.profileID = profileID
        self.auth = auth
        update(auth.currentUser)
        listener = auth.addStateDidChangeListener { [weak self] _, user in
            MainActor.assumeIsolated { self?.update(user) }
        }
    }

    isolated deinit {
        if let listener { auth.removeStateDidChangeListener(listener) }
    }

    func signIn(email: String, password: String) async throws(Problem) {
        try await run { try await self.auth.signIn(withEmail: Self.clean(email), password: password) }
    }

    func signUp(email: String, password: String) async throws(Problem) {
        guard password.count >= Self.minimumPasswordLength else { throw .weakPassword }
        try await run { try await self.auth.createUser(withEmail: Self.clean(email), password: password) }
    }

    /// Succeeds even if the email has no account, so it can't be used to find out who has one.
    func sendPasswordReset(email: String, language: AppLanguage) async throws(Problem) {
        auth.languageCode = language.localeIdentifier
        do {
            try await auth.sendPasswordReset(withEmail: Self.clean(email))
        } catch {
            let problem = Problem(error)
            if problem != .badLogin { throw problem }
        }
    }

    func signOut() throws(Problem) {
        do { try auth.signOut() } catch { throw Problem(error) }
        update(nil)
    }

    /// Signs a profile out when it is deleted from this device. The cloud account itself isn't deleted.
    static func forget(profileID: UUID) {
        try? auth(for: profileID)?.signOut()
    }

    /// True if this profile is signed in to BUDget Cloud on this device.
    static func hasSession(profileID: UUID) -> Bool {
        auth(for: profileID)?.currentUser != nil
    }

    /// Checks the password with the server again. Deleting an account needs a recent sign-in.
    func confirmPassword(_ password: String) async throws(Problem) {
        guard let user = auth.currentUser, let email = user.email else { throw .failed }
        do {
            _ = try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
        } catch {
            throw Problem(error)
        }
    }

    /// Deletes the Firebase user. Delete the user's documents first: afterwards the rules refuse them.
    func deleteUser() async throws(Problem) {
        guard let user = auth.currentUser else { throw .failed }
        do { try await user.delete() } catch { throw Problem(error) }
        update(nil)
    }

    private func run(_ work: () async throws -> AuthDataResult) async throws(Problem) {
        do { update(try await work().user) } catch { throw Problem(error) }
    }

    private func update(_ user: User?) {
        userID = user?.uid
        email = user?.email
    }

    private static func clean(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func auth(for profileID: UUID) -> Auth? {
        guard let app = CloudConfiguration.app(for: profileID) else { return nil }
        let auth = Auth.auth(app: app)
        if CloudConfiguration.usesLocalTestServer, auth.currentUser == nil { auth.useEmulator(withHost: "127.0.0.1", port: 9099) }
        return auth
    }
}
