import Foundation
import CryptoKit
import CommonCrypto
import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Password hashing

/// Slow, salted password hashing (PBKDF2-HMAC-SHA512, OWASP-recommended 210k iterations).
/// Stored format: `pbkdf2-sha512$<iterations>$<hex>`. Legacy single-round SHA-256 hex hashes
/// are still verified so existing accounts keep working, and are upgraded on the next sign-in.
nonisolated enum PasswordHasher {
    static let scheme = "pbkdf2-sha512"
    static let iterations: UInt32 = 210_000

    static func hash(_ password: String, salt: String, iterations: UInt32 = iterations) -> String {
        let derived = pbkdf2(password: password, salt: salt, iterations: iterations, length: 32)
        return "\(scheme)$\(iterations)$\(derived.hexString)"
    }

    static func isModern(_ stored: String) -> Bool {
        stored.hasPrefix(scheme + "$")
    }

    static func verify(_ password: String, salt: String, stored: String) -> Bool {
        if isModern(stored) {
            let parts = stored.split(separator: "$")
            guard parts.count == 3, let rounds = UInt32(parts[1]) else { return false }
            let candidate = pbkdf2(password: password, salt: salt, iterations: rounds, length: 32).hexString
            return constantTimeEquals(candidate, String(parts[2]))
        }
        return constantTimeEquals(legacyHash(password, salt: salt), stored)
    }

    /// The original v1 format: SHA-256("salt::password").
    static func legacyHash(_ password: String, salt: String) -> String {
        SHA256.hash(data: Data("\(salt)::\(password)".utf8)).hexString
    }

    static func pbkdf2(password: String, salt: String, iterations: UInt32, length: Int) -> Data {
        pbkdf2(password: Data(password.utf8), salt: Data(salt.utf8), iterations: iterations, length: length)
    }

    static func pbkdf2(password: Data, salt: Data, iterations: UInt32, length: Int) -> Data {
        var derived = Data(count: length)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
            password.withUnsafeBytes { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.baseAddress?.assumingMemoryBound(to: CChar.self),
                        password.count,
                        saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512),
                        iterations,
                        derivedBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        length
                    )
                }
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return derived
    }

    /// Compares without early exit so timing does not reveal how many characters matched.
    static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8), b = Array(rhs.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }
}

// MARK: - Brute-force protection

/// Tracks failed sign-ins per account and enforces an escalating lockout:
/// 5 failures → 30 s, then doubling per extra failure, capped at 15 minutes.
nonisolated struct SignInThrottle: Codable, Equatable, Sendable {
    static let freeAttempts = 5
    static let baseLockout: TimeInterval = 30
    static let maxLockout: TimeInterval = 15 * 60

    var failures: Int = 0
    var lockedUntil: Date?

    func isLocked(now: Date = Date()) -> Bool {
        guard let lockedUntil else { return false }
        return lockedUntil > now
    }

    var remainingFreeAttempts: Int { max(0, Self.freeAttempts - failures) }

    mutating func recordFailure(now: Date = Date()) {
        failures += 1
        guard failures >= Self.freeAttempts else { return }
        let exponent = Double(failures - Self.freeAttempts)
        let duration = min(Self.maxLockout, Self.baseLockout * pow(2, exponent))
        lockedUntil = now.addingTimeInterval(duration)
    }

    static func key(for accountId: UUID) -> String { "h2_signin_throttle_\(accountId.uuidString)" }

    static func load(for accountId: UUID, defaults: UserDefaults) -> SignInThrottle {
        guard let data = defaults.data(forKey: key(for: accountId)),
              let value = try? JSONDecoder().decode(SignInThrottle.self, from: data) else { return SignInThrottle() }
        return value
    }

    func save(for accountId: UUID, defaults: UserDefaults) {
        if failures == 0 {
            defaults.removeObject(forKey: Self.key(for: accountId))
        } else if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key(for: accountId))
        }
    }
}

// MARK: - Two-factor authentication (TOTP, RFC 6238)

/// Time-based one-time passwords compatible with Google Authenticator, Microsoft Authenticator,
/// Authy, 1Password and the iOS Passwords app. Works fully offline.
nonisolated enum TOTP {
    static let digits = 6
    static let period: TimeInterval = 30

    static func generateSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 20)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Base32.encode(Data(bytes))
    }

    static func code(secret: String, at date: Date = Date()) -> String? {
        guard let key = Base32.decode(secret) else { return nil }
        let counter = UInt64(floor(date.timeIntervalSince1970 / period))
        return code(key: key, counter: counter)
    }

    static func code(secret: String, digits customDigits: Int, period customPeriod: TimeInterval, at date: Date = Date()) -> String? {
        guard let key = Base32.decode(secret) else { return nil }
        let safePeriod = customPeriod > 0 ? customPeriod : period
        let safeDigits = (6...8).contains(customDigits) ? customDigits : digits
        let counter = UInt64(floor(date.timeIntervalSince1970 / safePeriod))
        var bigEndian = counter.bigEndian
        let message = Data(bytes: &bigEndian, count: MemoryLayout<UInt64>.size)
        let mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let binary = (UInt32(mac[offset] & 0x7f) << 24)
            | (UInt32(mac[offset + 1]) << 16)
            | (UInt32(mac[offset + 2]) << 8)
            | UInt32(mac[offset + 3])
        let value = binary % UInt32(pow(10, Double(safeDigits)))
        return String(format: "%0\(safeDigits)u", value)
    }

    static func code(key: Data, counter: UInt64) -> String {
        var bigEndian = counter.bigEndian
        let message = Data(bytes: &bigEndian, count: MemoryLayout<UInt64>.size)
        let mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let binary = (UInt32(mac[offset] & 0x7f) << 24)
            | (UInt32(mac[offset + 1]) << 16)
            | (UInt32(mac[offset + 2]) << 8)
            | UInt32(mac[offset + 3])
        let value = binary % UInt32(pow(10, Double(digits)))
        return String(format: "%0\(digits)u", value)
    }

    /// Accepts the current code and one step either side to tolerate clock drift.
    static func verify(_ input: String, secret: String, at date: Date = Date()) -> Bool {
        let cleaned = input.filter(\.isNumber)
        guard cleaned.count == digits else { return false }
        for step in [-1.0, 0, 1] {
            if let expected = code(secret: secret, at: date.addingTimeInterval(step * period)),
               PasswordHasher.constantTimeEquals(expected, cleaned) {
                return true
            }
        }
        return false
    }

    static func provisioningURL(secret: String, account: String, issuer: String = "BUDget") -> URL? {
        var components = URLComponents()
        components.scheme = "otpauth"
        components.host = "totp"
        components.path = "/\(issuer):\(account)"
        components.queryItems = [
            URLQueryItem(name: "secret", value: secret),
            URLQueryItem(name: "issuer", value: issuer),
            URLQueryItem(name: "algorithm", value: "SHA1"),
            URLQueryItem(name: "digits", value: "\(digits)"),
            URLQueryItem(name: "period", value: "\(Int(period))")
        ]
        return components.url
    }

    /// Groups the secret in blocks of 4 for manual entry.
    static func formattedSecret(_ secret: String) -> String {
        stride(from: 0, to: secret.count, by: 4).map { start in
            let begin = secret.index(secret.startIndex, offsetBy: start)
            let end = secret.index(begin, offsetBy: min(4, secret.count - start))
            return String(secret[begin..<end])
        }.joined(separator: " ")
    }
}

nonisolated enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    static func encode(_ data: Data) -> String {
        var output = ""
        var buffer: UInt32 = 0
        var bits = 0
        for byte in data {
            buffer = (buffer << 8) | UInt32(byte)
            bits += 8
            while bits >= 5 {
                output.append(alphabet[Int((buffer >> UInt32(bits - 5)) & 31)])
                bits -= 5
            }
        }
        if bits > 0 {
            output.append(alphabet[Int((buffer << UInt32(5 - bits)) & 31)])
        }
        return output
    }

    static func decode(_ string: String) -> Data? {
        let cleaned = string.uppercased().filter { !$0.isWhitespace && $0 != "=" && $0 != "-" }
        var lookup: [Character: UInt32] = [:]
        for (index, char) in alphabet.enumerated() { lookup[char] = UInt32(index) }
        var buffer: UInt32 = 0
        var bits = 0
        var output = Data()
        for char in cleaned {
            guard let value = lookup[char] else { return nil }
            buffer = (buffer << 5) | value
            bits += 5
            if bits >= 8 {
                output.append(UInt8((buffer >> UInt32(bits - 8)) & 0xff))
                bits -= 8
            }
        }
        return output.isEmpty ? nil : output
    }
}

// MARK: - Recovery codes

/// Ten single-use codes like `K7QH-2MXD`. Only their hashes are stored; each one can bypass 2FA
/// once or reset a forgotten password.
nonisolated enum RecoveryCodes {
    static let count = 10
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") // no 0/O/1/I

    static func generate(count: Int = count) -> [String] {
        (0..<count).map { _ in
            var bytes = [UInt8](repeating: 0, count: 8)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            let chars = bytes.map { alphabet[Int($0) % alphabet.count] }
            return String(chars[0..<4]) + "-" + String(chars[4..<8])
        }
    }

    static func normalize(_ code: String) -> String {
        code.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    static func hash(_ code: String, salt: String) -> String {
        SHA256.hash(data: Data("h2-recovery::\(salt)::\(normalize(code))".utf8)).hexString
    }

    /// Returns the index of the matching hash, if any.
    static func match(_ code: String, salt: String, hashes: [String]) -> Int? {
        let candidate = hash(code, salt: salt)
        return hashes.firstIndex { PasswordHasher.constantTimeEquals($0, candidate) }
    }
}

// MARK: - Encrypted backups

/// A password-protected backup file. Still a `.json` file (so the existing importers accept it),
/// but the payload is AES-256-GCM encrypted with a key derived from the backup password.
nonisolated struct EncryptedBackupEnvelope: Codable, Sendable {
    static let formatTag = "h2-encrypted-backup"
    static let iterations: UInt32 = 210_000
    /// The same limits as the web & Android versions.
    static let acceptedIterations: ClosedRange<UInt32> = 1...5_000_000

    var format: String = formatTag
    var version: Int = 1
    var kdf: String = PasswordHasher.scheme
    var iterations: UInt32
    var salt: String
    var sealed: String
    var createdAt: Date

    enum EnvelopeError: LocalizedError {
        case passwordTooShort
        case wrongPassword
        case notEncrypted

        var errorDescription: String? {
            switch self {
            case .passwordTooShort: return "Use a backup password of at least 8 characters."
            case .wrongPassword: return "That backup password is incorrect, or the file was modified."
            case .notEncrypted: return "This file is not an encrypted BUDget backup."
            }
        }
    }

    static func seal(_ plaintext: Data, password: String, iterations: UInt32 = iterations) throws -> Data {
        guard password.count >= 8 else { throw EnvelopeError.passwordTooShort }
        var saltBytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, saltBytes.count, &saltBytes)
        let salt = Data(saltBytes)
        let key = SymmetricKey(data: PasswordHasher.pbkdf2(password: Data(password.utf8), salt: salt, iterations: iterations, length: 32))
        guard let combined = try AES.GCM.seal(plaintext, using: key).combined else { throw EnvelopeError.wrongPassword }
        let envelope = EncryptedBackupEnvelope(
            iterations: iterations,
            salt: salt.base64EncodedString(),
            sealed: combined.base64EncodedString(),
            createdAt: Date()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(envelope)
    }

    static func isEncrypted(_ data: Data) -> Bool {
        envelope(from: data) != nil
    }

    static func envelope(from data: Data) -> EncryptedBackupEnvelope? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let envelope = try? decoder.decode(EncryptedBackupEnvelope.self, from: data),
              envelope.format == formatTag else { return nil }
        return envelope
    }

    static func open(_ data: Data, password: String) throws -> Data {
        guard let envelope = envelope(from: data) else { throw EnvelopeError.notEncrypted }
        // A file someone changed could ask for zero rounds, which would crash, or billions, which would freeze the app.
        guard let salt = Data(base64Encoded: envelope.salt), !salt.isEmpty,
              let combined = Data(base64Encoded: envelope.sealed),
              acceptedIterations.contains(envelope.iterations) else { throw EnvelopeError.wrongPassword }
        let key = SymmetricKey(data: PasswordHasher.pbkdf2(password: Data(password.utf8), salt: salt, iterations: envelope.iterations, length: 32))
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: combined), using: key)
        } catch {
            throw EnvelopeError.wrongPassword
        }
    }
}

// MARK: - Security activity log

nonisolated struct SecurityEvent: Identifiable, Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case signIn, signInFailed, lockedOut, biometricSignIn
        case passwordChanged, passwordReset
        case twoFactorEnabled, twoFactorDisabled, twoFactorFailed, recoveryCodeUsed, recoveryCodesRegenerated
        case backupExported, backupImported
        case appLockEnabled, appLockDisabled, appLockRecovered
        case vaultUnlocked, vpnConfigured

        var title: String {
            switch self {
            case .signIn: return "Signed in"
            case .signInFailed: return "Wrong password"
            case .lockedOut: return "Sign-in locked"
            case .biometricSignIn: return "Signed in with Face ID"
            case .passwordChanged: return "Password changed"
            case .passwordReset: return "Password reset"
            case .twoFactorEnabled: return "Two-factor turned on"
            case .twoFactorDisabled: return "Two-factor turned off"
            case .twoFactorFailed: return "Wrong 2FA code"
            case .recoveryCodeUsed: return "Recovery code used"
            case .recoveryCodesRegenerated: return "New recovery codes"
            case .backupExported: return "Encrypted backup exported"
            case .backupImported: return "Backup imported"
            case .appLockEnabled: return "App lock turned on"
            case .appLockDisabled: return "App lock turned off"
            case .appLockRecovered: return "App lock recovered"
            case .vaultUnlocked: return "Password vault unlocked"
            case .vpnConfigured: return "VPN & DNS shield updated"
            }
        }

        var icon: String {
            switch self {
            case .signIn, .biometricSignIn: return "person.badge.key.fill"
            case .signInFailed, .twoFactorFailed: return "xmark.shield.fill"
            case .lockedOut: return "lock.trianglebadge.exclamationmark.fill"
            case .passwordChanged, .passwordReset: return "key.fill"
            case .twoFactorEnabled, .recoveryCodesRegenerated: return "checkmark.shield.fill"
            case .twoFactorDisabled: return "shield.slash.fill"
            case .recoveryCodeUsed: return "ticket.fill"
            case .appLockEnabled: return "lock.fill"
            case .appLockDisabled, .appLockRecovered: return "lock.open.fill"
            case .backupExported, .backupImported: return "externaldrive.fill.badge.checkmark"
            case .vaultUnlocked: return "key.viewfinder"
            case .vpnConfigured: return "network.badge.shield.half.filled"
            }
        }

        var isWarning: Bool {
            switch self {
            case .signInFailed, .lockedOut, .twoFactorFailed, .twoFactorDisabled, .recoveryCodeUsed, .passwordReset, .appLockDisabled, .appLockRecovered: return true
            default: return false
            }
        }
    }

    var id = UUID()
    var kind: Kind
    var date: Date
    var detail: String?
}

// MARK: - Helpers

nonisolated extension Sequence where Element == UInt8 {
    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}

// MARK: - App-level security preferences & privacy shield

enum H2SecurityPreferences {
    static let privacyShieldKey = "h2_privacy_shield_enabled"
    static let relockGraceKey = "h2_relock_grace_seconds"
    static let relockGraceOptions: [(seconds: Int, label: String)] = [
        (0, "Immediately"), (60, "After 1 minute"), (300, "After 5 minutes"), (900, "After 15 minutes")
    ]
}

#if os(iOS)
/// Shows a full-screen cover in its own window above every sheet while the app is inactive,
/// so the App Switcher snapshot never contains balances, cards or IDs.
@MainActor
final class PrivacyShieldController {
    /// Who asked for the shield. It stays up until every requester releases it.
    enum Reason: Hashable {
        case app
        case vault
    }

    static let shared = PrivacyShieldController()
    private var window: UIWindow?
    private var reasons: Set<Reason> = []

    func setVisible(_ visible: Bool, reason: Reason = .app) {
        if visible { reasons.insert(reason) } else { reasons.remove(reason) }
        if !reasons.isEmpty {
            guard window == nil,
                  let scene = UIApplication.shared.connectedScenes
                    .compactMap({ $0 as? UIWindowScene })
                    .first(where: { $0.activationState != .unattached }) else { return }
            let shield = UIWindow(windowScene: scene)
            shield.windowLevel = .alert + 1
            let host = UIHostingController(rootView: PrivacyShieldView())
            host.view.backgroundColor = .clear
            shield.rootViewController = host
            shield.isHidden = false
            window = shield
        } else {
            window?.isHidden = true
            window = nil
        }
    }
}
#else
@MainActor
final class PrivacyShieldController {
    enum Reason: Hashable {
        case app
        case vault
    }

    static let shared = PrivacyShieldController()
    func setVisible(_ visible: Bool, reason: Reason = .app) {}
}
#endif

/// Buddy naps over your numbers in the App Switcher.
struct PrivacyShieldView: View {
    @AppStorage(AppIconChoice.key) private var icon = AppIconChoice.classic

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 6) {
                BuddySceneView(place: .night, picture: Image(SeasonLook.outfit(icon).buddy), globe: H2Theme.globe(.night), ground: Color(white: 0.085), hasLightFace: SeasonLook.outfit(icon) == .white, isAlive: false)
                    .frame(width: 300)
                Text(H2L10n.t("Shhh."))
                    .font(.system(size: 60, weight: .heavy, design: .rounded))
                    .tracking(-2)
                Text(H2L10n.t("Your money is hidden."))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .opacity(0.8)
            }
            .foregroundStyle(.white)
        }
        .environment(\.colorScheme, .dark)
    }
}

/// Copies sensitive text that stays on this device (no Universal Clipboard) and clears itself.
enum H2Clipboard {
    @MainActor
    static func copy(_ text: String, expiresAfter seconds: TimeInterval) {
        #if os(iOS)
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: text]],
            options: [.expirationDate: Date().addingTimeInterval(seconds), .localOnly: true]
        )
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

// MARK: - Email verification code challenge (for Password & App-Lock recovery)

/// Manages time-limited 6-digit email verification challenges stored as salted hashes in Keychain.
/// Delivers via BUDget Cloud email reset or an on-device verification alert when working offline.
@MainActor
final class EmailVerificationService {
    static let shared = EmailVerificationService()
    static let lifetime: TimeInterval = 10 * 60

    struct Challenge: Codable {
        var accountId: UUID
        var email: String
        var salt: String
        var codeHash: String
        var expiresAt: Date
        var remainingAttempts: Int = 5
    }

    private func keychainKey(for accountId: UUID) -> String {
        "h2-email-verify-\(accountId.uuidString)"
    }

    /// Generates a cryptographically random 6-digit code, persists only its salted hash, and returns the preview code for offline alert delivery.
    @discardableResult
    func issueCode(for accountId: UUID, email: String, now: Date = Date()) -> String {
        var bytes = [UInt8](repeating: 0, count: 4)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let raw = bytes.withUnsafeBytes { $0.load(as: UInt32.self) } % 1_000_000
        let code = String(format: "%06u", raw)
        let salt = UUID().uuidString
        let challenge = Challenge(
            accountId: accountId,
            email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            salt: salt,
            codeHash: PasswordHasher.hash(code, salt: salt, iterations: 20_000),
            expiresAt: now.addingTimeInterval(Self.lifetime),
            remainingAttempts: 5
        )
        if let data = try? JSONEncoder().encode(challenge) {
            PrivateKeychain.write(data, keychainKey(for: accountId))
        }
        return code
    }

    func hasActiveChallenge(for accountId: UUID, now: Date = Date()) -> Bool {
        guard let data = PrivateKeychain.read(keychainKey(for: accountId)),
              let challenge = try? JSONDecoder().decode(Challenge.self, from: data) else { return false }
        return challenge.expiresAt > now && challenge.remainingAttempts > 0
    }

    func verify(_ code: String, for accountId: UUID, now: Date = Date()) -> Bool {
        let cleaned = code.filter(\.isNumber)
        guard cleaned.count == 6,
              let data = PrivateKeychain.read(keychainKey(for: accountId)),
              var challenge = try? JSONDecoder().decode(Challenge.self, from: data) else { return false }

        guard challenge.expiresAt > now, challenge.remainingAttempts > 0 else {
            PrivateKeychain.delete(keychainKey(for: accountId))
            return false
        }

        if PasswordHasher.verify(cleaned, salt: challenge.salt, stored: challenge.codeHash) {
            PrivateKeychain.delete(keychainKey(for: accountId))
            return true
        }

        challenge.remainingAttempts -= 1
        if challenge.remainingAttempts <= 0 {
            PrivateKeychain.delete(keychainKey(for: accountId))
        } else if let updated = try? JSONEncoder().encode(challenge) {
            PrivateKeychain.write(updated, keychainKey(for: accountId))
        }
        return false
    }
}

