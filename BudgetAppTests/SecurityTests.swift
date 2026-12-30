import Foundation
import SwiftData
import Testing
@testable import BudgetApp

@MainActor
@Suite(.serialized)
struct SecurityTests {

    private let password = "Correct-Horse-9"

    private func makeStore() -> (store: AppDataStore, suiteName: String) {
        let suiteName = "ca.sheridancollege.BudgetApp.securitytests.\(UUID().uuidString)"
        let store = AppDataStore(
            database: BudgetDatabase(inMemory: true),
            defaults: UserDefaults(suiteName: suiteName)!,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: false
        )
        _ = store.createFreshAccount(
            displayName: "Security Tester",
            username: "sectester",
            email: "sec@example.com",
            password: password,
            role: .owner,
            avatarEmoji: "🔐",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: false
        )
        return (store, suiteName)
    }

    /// `Result<Void, _>` isn't Equatable, so compare via the error.
    private func failure<E: Error>(_ result: Result<Void, E>) -> E? {
        if case .failure(let error) = result { return error }
        return nil
    }

    private func succeeded<E: Error>(_ result: Result<Void, E>) -> Bool {
        if case .success = result { return true }
        return false
    }

    private func cleanup(_ suiteName: String) {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    // MARK: Hashing

    @Test func passwordsUsePBKDF2AndLegacyHashesUpgradeOnSignIn() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let profile = try #require(store.activeProfile)
        #expect(profile.passwordHash.hasPrefix("pbkdf2-sha512$210000$"))
        #expect(!profile.passwordHash.contains(password))
        #expect(profile.verifyPassword(password))
        #expect(!profile.verifyPassword("wrong-password"))

        // Simulate an account saved by an older build (single SHA-256).
        var legacy = profile
        legacy.passwordHash = PasswordHasher.legacyHash(password, salt: legacy.salt)
        #expect(legacy.verifyPassword(password))
        #expect(!legacy.hasModernPasswordHash)
        let idx = try #require(store.profiles.firstIndex { $0.id == profile.id })
        store.profiles[idx] = legacy
        store.signOut()
        #expect(store.attemptSignIn(usernameOrEmail: "sectester", password: password) == .success)
        #expect(store.profiles[idx].hasModernPasswordHash)
        #expect(store.profiles[idx].verifyPassword(password))
    }

    // MARK: Lockout

    @Test func repeatedWrongPasswordsLockTheAccountTemporarily() {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        store.signOut()
        let start = Date()
        for attempt in 1...4 {
            #expect(store.attemptSignIn(usernameOrEmail: "sectester", password: "nope", now: start) == .invalidCredentials(remainingAttempts: 5 - attempt))
        }
        guard case .lockedOut(let until) = store.attemptSignIn(usernameOrEmail: "sectester", password: "nope", now: start) else {
            Issue.record("Expected a lockout after 5 failures")
            return
        }
        #expect(abs(until.timeIntervalSince(start) - 30) < 0.5)
        // Even the right password is refused while locked.
        #expect(store.attemptSignIn(usernameOrEmail: "sectester", password: password, now: start.addingTimeInterval(10)) == .lockedOut(until: until))
        #expect(!store.isSignedIn)
        // After the lock expires, the right password works and resets the counter.
        #expect(store.attemptSignIn(usernameOrEmail: "sectester", password: password, now: start.addingTimeInterval(31)) == .success)
        #expect(store.securityLog().contains { $0.kind == .lockedOut })
    }

    @Test func lockoutDoublesAndCapsAtFifteenMinutes() {
        var throttle = SignInThrottle()
        let now = Date()
        for _ in 0..<5 { throttle.recordFailure(now: now) }
        #expect(throttle.lockedUntil == now.addingTimeInterval(30))
        throttle.recordFailure(now: now)
        #expect(throttle.lockedUntil == now.addingTimeInterval(60))
        for _ in 0..<20 { throttle.recordFailure(now: now) }
        #expect(throttle.lockedUntil == now.addingTimeInterval(15 * 60))
    }

    // MARK: TOTP

    @Test func totpMatchesRFC6238TestVectors() throws {
        let secret = Base32.encode(Data("12345678901234567890".utf8))
        #expect(secret == "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")
        #expect(Base32.decode(secret) == Data("12345678901234567890".utf8))
        // RFC 6238 SHA-1 vectors, truncated to 6 digits.
        #expect(TOTP.code(secret: secret, at: Date(timeIntervalSince1970: 59)) == "287082")
        #expect(TOTP.code(secret: secret, at: Date(timeIntervalSince1970: 1_111_111_109)) == "081804")
        #expect(TOTP.code(secret: secret, at: Date(timeIntervalSince1970: 1_234_567_890)) == "005924")
        // ±30 s drift accepted, 2 steps rejected.
        let t = Date(timeIntervalSince1970: 1_111_111_109)
        #expect(TOTP.verify("081804", secret: secret, at: t.addingTimeInterval(30)))
        #expect(!TOTP.verify("081804", secret: secret, at: t.addingTimeInterval(90)))
        let url = try #require(TOTP.provisioningURL(secret: secret, account: "sectester"))
        #expect(url.absoluteString.hasPrefix("otpauth://totp/BUDget:sectester?secret=\(secret)"))
    }

    // MARK: 2FA sign-in

    @Test func twoFactorRequiresCodeAfterPasswordAndAcceptsRecoveryCodesOnce() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let enrollment = try #require(store.beginTwoFactorEnrollment())
        let codeNow = try #require(TOTP.code(secret: enrollment.secret))
        let recovery = try #require(store.confirmTwoFactorEnrollment(secret: enrollment.secret, code: codeNow))
        #expect(recovery.count == 10)
        #expect(store.activeProfile?.isTwoFactorEnabled == true)
        #expect(store.activeProfile?.recoveryCodeHashes.contains(recovery[0]) == false)

        store.signOut()
        let accountId = try #require(store.profiles.first?.id)
        #expect(store.attemptSignIn(usernameOrEmail: "sectester", password: password) == .needsTwoFactor(accountId: accountId))
        #expect(!store.isSignedIn)
        #expect(store.signIn(usernameOrEmail: "sectester", password: password) == false)
        #expect(store.completeTwoFactorSignIn(code: "12345") != .success)
        #expect(!store.isSignedIn)
        #expect(store.completeTwoFactorSignIn(code: try #require(TOTP.code(secret: enrollment.secret))) == .success)
        #expect(store.isSignedIn)

        // Recovery code works once, in either case/format.
        store.signOut()
        _ = store.attemptSignIn(usernameOrEmail: "sectester", password: password)
        #expect(store.completeTwoFactorSignIn(code: recovery[0].lowercased().replacingOccurrences(of: "-", with: "")) == .success)
        store.signOut()
        _ = store.attemptSignIn(usernameOrEmail: "sectester", password: password)
        #expect(store.completeTwoFactorSignIn(code: recovery[0]) != .success)
        #expect(store.profiles.first?.recoveryCodeHashes.count == 9)
    }

    @Test func secondStepCannotBeUsedWithoutPasswordOrAfterExpiry() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let enrollment = try #require(store.beginTwoFactorEnrollment())
        _ = store.confirmTwoFactorEnrollment(secret: enrollment.secret, code: try #require(TOTP.code(secret: enrollment.secret)))
        store.signOut()
        // No password step yet.
        #expect(store.completeTwoFactorSignIn(code: try #require(TOTP.code(secret: enrollment.secret))) != .success)
        // Expired challenge.
        let start = Date()
        _ = store.attemptSignIn(usernameOrEmail: "sectester", password: password, now: start)
        let later = start.addingTimeInterval(AppDataStore.twoFactorChallengeLifetime + 1)
        #expect(store.completeTwoFactorSignIn(code: try #require(TOTP.code(secret: enrollment.secret, at: later)), now: later) != .success)
        #expect(!store.isSignedIn)
    }

    @Test func disablingTwoFactorNeedsPasswordAndCode() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let enrollment = try #require(store.beginTwoFactorEnrollment())
        _ = store.confirmTwoFactorEnrollment(secret: enrollment.secret, code: try #require(TOTP.code(secret: enrollment.secret)))
        #expect(!store.disableTwoFactor(password: "wrong", code: try #require(TOTP.code(secret: enrollment.secret))))
        #expect(!store.disableTwoFactor(password: password, code: "111111") || TOTP.verify("111111", secret: enrollment.secret))
        #expect(store.disableTwoFactor(password: password, code: try #require(TOTP.code(secret: enrollment.secret))))
        #expect(store.activeProfile?.isTwoFactorEnabled == false)
    }

    // MARK: Password reset

    @Test func recoveryCodeResetsPasswordOnce() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let codes = try #require(store.regenerateRecoveryCodes(password: password))
        #expect(store.regenerateRecoveryCodes(password: "wrong") == nil)
        store.signOut()

        #expect(failure(store.resetPasswordWithRecoveryCode(usernameOrEmail: "sectester", recoveryCode: "AAAA-BBBB", newPassword: "New-Password-1", confirm: "New-Password-1")) == .invalidRecoveryCode)
        #expect(failure(store.resetPasswordWithRecoveryCode(usernameOrEmail: "sectester", recoveryCode: codes[3], newPassword: "short", confirm: "short")) == .tooShort)
        #expect(succeeded(store.resetPasswordWithRecoveryCode(usernameOrEmail: "sectester", recoveryCode: codes[3], newPassword: "New-Password-1", confirm: "New-Password-1")))
        #expect(failure(store.resetPasswordWithRecoveryCode(usernameOrEmail: "sectester", recoveryCode: codes[3], newPassword: "Other-Password-2", confirm: "Other-Password-2")) == .invalidRecoveryCode)

        #expect(store.signIn(usernameOrEmail: "sectester", password: password) == false)
        #expect(store.signIn(usernameOrEmail: "sectester", password: "New-Password-1"))
        #expect(store.securityLog().contains { $0.kind == .passwordReset })
    }

    @Test func faceIDResetRespectsSettingAndTwoFactor() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        let id = try #require(store.activeProfileId)
        let enrollment = try #require(store.beginTwoFactorEnrollment())
        _ = store.confirmTwoFactorEnrollment(secret: enrollment.secret, code: try #require(TOTP.code(secret: enrollment.secret)))

        #expect(failure(store.resetPasswordAfterDeviceOwnerAuthentication(accountId: id, twoFactorCode: nil, newPassword: "Face-Reset-123", confirm: "Face-Reset-123")) == .twoFactorRequired)
        let good = try #require(TOTP.code(secret: enrollment.secret))
        #expect(succeeded(store.resetPasswordAfterDeviceOwnerAuthentication(accountId: id, twoFactorCode: good, newPassword: "Face-Reset-123", confirm: "Face-Reset-123")))
        #expect(store.activeProfile?.verifyPassword("Face-Reset-123") == true)

        store.setDeviceOwnerPasswordReset(false)
        #expect(failure(store.resetPasswordAfterDeviceOwnerAuthentication(accountId: id, twoFactorCode: good, newPassword: "Another-Pass-9", confirm: "Another-Pass-9")) == .deviceResetNotAllowed)
    }

    // MARK: Backups

    @Test func encryptedBackupRoundTripsAndRejectsWrongPassword() throws {
        let (store, suite) = makeStore()
        defer { cleanup(suite) }
        store.categories = [BudgetCategory(name: "Rent", budgetLimit: 1800, colorHex: "7C3AED", iconName: "house.fill", isEssential: true)]
        let sealed = try store.exportEncryptedBackup(password: "Backup-Pass-1")
        #expect(EncryptedBackupEnvelope.isEncrypted(sealed))
        #expect(String(data: sealed, encoding: .utf8)?.contains("Rent") == false)
        #expect(throws: EncryptedBackupEnvelope.EnvelopeError.self) { try store.exportEncryptedBackup(password: "short") }

        store.categories = []
        #expect(failure(store.importBackupFile(sealed, password: "wrong-password")) == .wrongPassword)
        #expect(store.categories.isEmpty)
        #expect(succeeded(store.importBackupFile(sealed, password: "Backup-Pass-1")))
        #expect(store.categories.first?.name == "Rent")
    }

    /// Zero rounds used to crash the app, & a huge number would have frozen it.
    @Test(arguments: [("0", "AAECAwQFBgcICQoLDA0ODw=="), ("4294967295", "AAECAwQFBgcICQoLDA0ODw=="), ("210000", "")])
    func tamperedBackupIsRefused(iterations: String, salt: String) {
        let file = Data(#"{"createdAt":"2027-01-01T00:00:00Z","format":"h2-encrypted-backup","iterations":\#(iterations),"kdf":"pbkdf2-sha512","salt":"\#(salt)","sealed":"AAECAwQFBgcICQoLgweofkLPs8UwhHDHuiomX1nFjKd/4Fwk9nGSZjB3mdGeUA==","version":1}"#.utf8)
        #expect(EncryptedBackupEnvelope.isEncrypted(file))
        #expect(throws: EncryptedBackupEnvelope.EnvelopeError.self) { try EncryptedBackupEnvelope.open(file, password: "made-up-password") }
    }

    @Test func restoringBackupNeverSignsInWithoutThePassword() throws {
        let (source, suiteA) = makeStore()
        defer { cleanup(suiteA) }
        let packetData = try #require(try? JSONEncoder().encode(H2CrossDeviceSyncPacket(
            profiles: source.profiles,
            bundles: [],
            activeAccountId: source.activeProfileId,
            lastSyncedAt: Date(),
            sourceDeviceName: "Backup"
        )))

        let suiteB = "ca.sheridancollege.BudgetApp.securitytests.\(UUID().uuidString)"
        defer { cleanup(suiteB) }
        let target = AppDataStore(database: BudgetDatabase(inMemory: true), defaults: UserDefaults(suiteName: suiteB)!, enableExternalSyncEffects: false, seedDefaultOwnerAccounts: false)
        let blank = target.restoreAccountBackup(from: packetData, username: "sectester", password: "")
        #expect(blank.success == false)
        #expect(!target.isSignedIn)
        let good = target.restoreAccountBackup(from: packetData, username: "sectester", password: password)
        #expect(good.success)
        #expect(target.isSignedIn)
    }

    @Test func databaseEncryptsProfilesAndBundlesAtRestWithoutPlaintextMirrors() throws {
        let database = BudgetDatabase(inMemory: true)
        let suite = "ca.sheridancollege.BudgetApp.dbtests.\(UUID().uuidString)"
        defer { cleanup(suite) }
        let store = AppDataStore(
            database: database,
            defaults: UserDefaults(suiteName: suite)!,
            enableExternalSyncEffects: false,
            seedDefaultOwnerAccounts: false
        )
        _ = store.createFreshAccount(
            displayName: "Private Owner",
            username: "hiddenowner",
            email: "hidden@secret.example",
            password: password,
            role: .owner,
            avatarEmoji: "🔐",
            currency: .cad,
            themeAccent: .royalPurple,
            includeStarterCategories: false
        )
        store.addCategory(name: "Secret Rent", limit: 2450, colorHex: "7C3AED", icon: "house.fill", isEssential: true)

        let context = try #require(database.container?.mainContext)
        let profileRows = try context.fetch(FetchDescriptor<SDUserProfile>())
        let vaultRows = try context.fetch(FetchDescriptor<SDAccountVault>())
        let txMirrorRows = try context.fetch(FetchDescriptor<SDTransactionRecord>())
        let cardMirrorRows = try context.fetch(FetchDescriptor<SDWalletCardRecord>())

        #expect(profileRows.count == 1)
        #expect(vaultRows.count == 1)
        #expect(txMirrorRows.isEmpty)
        #expect(cardMirrorRows.isEmpty)

        let rawProfile = try #require(profileRows.first)
        #expect(rawProfile.username.isEmpty)
        #expect(rawProfile.email.isEmpty)
        #expect(rawProfile.displayName.isEmpty)
        #expect(rawProfile.payloadData.starts(with: BudgetDatabase.sealedMagic))
        #expect(String(data: rawProfile.payloadData, encoding: .utf8)?.contains("hidden@secret.example") != true)

        let rawVault = try #require(vaultRows.first)
        #expect(rawVault.bundleData.starts(with: BudgetDatabase.sealedMagic))
        #expect(String(data: rawVault.bundleData, encoding: .utf8)?.contains("Secret Rent") != true)

        // Decodes cleanly via database API, and rejects tampered ciphertext.
        let accountId = try #require(store.activeProfileId)
        #expect(database.fetchBundle(for: accountId)?.categories.first?.name == "Secret Rent")
        rawVault.bundleData[rawVault.bundleData.count - 1] ^= 0xFF
        try context.save()
        #expect(database.fetchBundle(for: accountId) == nil)
    }
}
