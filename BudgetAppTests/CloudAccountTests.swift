import FirebaseAuth
import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct CloudAccountTests {
    @Test func explainsSignInProblems() {
        func problem(_ code: AuthErrorCode) -> CloudAccount.Problem {
            .init(NSError(domain: AuthErrorDomain, code: code.rawValue))
        }
        // The same message for a wrong password and an unknown email, so neither gives away who has an account.
        #expect(problem(.wrongPassword) == .badLogin)
        #expect(problem(.userNotFound) == .badLogin)
        #expect(problem(.invalidEmail) == .badEmail)
        #expect(problem(.invalidCredential) == .badLogin)
        #expect(problem(.emailAlreadyInUse) == .emailUsed)
        #expect(problem(.networkError) == .offline)
        #expect(problem(.tooManyRequests) == .tooManyTries)
        #expect(problem(.internalError) == .failed)
        #expect(CloudAccount.Problem(CocoaError(.fileNoSuchFile)) == .failed)
    }

    @Test func everyMessageHasAnArabicTranslation() {
        let problems: [CloudAccount.Problem] = [.badLogin, .badEmail, .emailUsed, .weakPassword, .offline, .tooManyTries, .failed]
        for text in problems.map(\.message) + ["Connect to BUDget Cloud", "Stop syncing and sign out?"] {
            #expect(H2L10n.t(text, language: .arabic) != text, "\(text)")
        }
    }

    @Test func tellsEmailsFromUsernames() {
        for email in ["name@example.com", " first.last@school.ca "] { #expect(CloudArrival.isEmail(email), "\(email)") }
        for name in ["h2", "@h2", "layla", "name@", "@example.com", "a@b@c.com", "name@example", ""] { #expect(!CloudArrival.isEmail(name), "\(name)") }
    }

    @Test func signingInOnANewDeviceIsTranslated() {
        let problems: [CloudArrival.Problem] = [.alreadyHere(username: "layla"), .unreadable, .notSetUp]
        for text in problems.map(\.message) + ["Enter your BUDget Cloud password.", "New device? Use your BUDget Cloud email & password to bring your budget here."] {
            #expect(H2L10n.t(text, language: .arabic) != text, "\(text)")
        }
    }

    @Test(.disabled(if: CloudConfiguration.isAvailable)) func isOffWhenTheBuildIsNotSetUp() {
        #expect(CloudAccount(profileID: UUID()) == nil)
        CloudAccount.forget(profileID: UUID())
    }
}

/// Runs only against the test server on this Mac, with made-up accounts:
/// `firebase emulators:start --only auth --project demo-budget`, then test with `TEST_RUNNER_BUDGET_CLOUD_EMULATOR=1`.
@MainActor
@Suite(.serialized, .enabled(if: CloudConfiguration.usesLocalTestServer))
struct CloudAccountServerTests {
    private let password = "made-up-password"
    private func newEmail() -> String { "test-\(UUID().uuidString.lowercased())@example.com" }

    @Test func createsSignsOutAndSignsBackIn() async throws {
        let account = try #require(CloudAccount(profileID: UUID()))
        let email = newEmail()
        #expect(!account.isSignedIn)

        try await account.signUp(email: "  \(email) ", password: password)
        let userID = try #require(account.userID)
        #expect(account.email == email)

        try account.signOut()
        #expect(!account.isSignedIn && account.email == nil)

        try await account.signIn(email: email, password: password)
        #expect(account.userID == userID)
        try account.signOut()
    }

    @Test func rejectsBadDetails() async throws {
        let account = try #require(CloudAccount(profileID: UUID()))
        let email = newEmail()
        await #expect(throws: CloudAccount.Problem.weakPassword) { try await account.signUp(email: email, password: "too-short") }
        await #expect(throws: CloudAccount.Problem.badLogin) { try await account.signIn(email: email, password: password) }

        try await account.signUp(email: email, password: password)
        try account.signOut()
        await #expect(throws: CloudAccount.Problem.badLogin) { try await account.signIn(email: email, password: "wrong-password") }
        await #expect(throws: CloudAccount.Problem.emailUsed) { try await account.signUp(email: email, password: password) }
        #expect(!account.isSignedIn)
    }

    @Test func resetDoesNotRevealWhoHasAnAccount() async throws {
        let account = try #require(CloudAccount(profileID: UUID()))
        try await account.sendPasswordReset(email: newEmail(), language: .english)
    }

    @Test func profilesOnOneDeviceStaySeparate() async throws {
        let (firstProfile, secondProfile) = (UUID(), UUID())
        let first = try #require(CloudAccount(profileID: firstProfile))
        let second = try #require(CloudAccount(profileID: secondProfile))
        try await first.signUp(email: newEmail(), password: password)
        #expect(!second.isSignedIn)

        try await second.signUp(email: newEmail(), password: password)
        #expect(first.userID != second.userID)

        // Opening the screen again finds the saved session.
        #expect(CloudAccount(profileID: firstProfile)?.userID == first.userID)

        CloudAccount.forget(profileID: firstProfile)
        #expect(CloudAccount(profileID: firstProfile)?.isSignedIn == false)
        #expect(CloudAccount(profileID: secondProfile)?.isSignedIn == true)
        CloudAccount.forget(profileID: secondProfile)
    }
}
