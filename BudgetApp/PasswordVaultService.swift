import Foundation
import CryptoKit
import Combine
import SwiftUI

// MARK: - Password Vault Models

nonisolated enum VaultCredentialCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case banking = "Banking"
    case cards = "Cards"
    case login = "Logins"
    case email = "Email"
    case shopping = "Shopping"
    case government = "Government"
    case social = "Social"
    case work = "Work"
    case other = "Other"

    var id: String { rawValue }

    static var editableCases: [VaultCredentialCategory] {
        allCases.filter { $0 != .all }
    }

    var icon: String {
        switch self {
        case .all: return "tray.full.fill"
        case .banking: return "building.columns.fill"
        case .cards: return "creditcard.fill"
        case .login: return "key.fill"
        case .email: return "envelope.fill"
        case .shopping: return "bag.fill"
        case .government: return "checkmark.seal.fill"
        case .social: return "person.2.fill"
        case .work: return "briefcase.fill"
        case .other: return "folder.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .all: return "8B5CF6"
        case .banking: return "10B981"
        case .cards: return "3B82F6"
        case .login: return "A855F7"
        case .email: return "06B6D4"
        case .shopping: return "F97316"
        case .government: return "EAB308"
        case .social: return "EC4899"
        case .work: return "6366F1"
        case .other: return "64748B"
        }
    }
}

nonisolated enum PasswordVaultItemKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case login = "Logins"
    case passkey = "Passkeys"
    case wifi = "Wi-Fi"
    case totp = "2FA Codes"
    case note = "Secure Notes"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .login: return "key.fill"
        case .passkey: return "person.badge.key.fill"
        case .wifi: return "wifi"
        case .totp: return "lock.shield.fill"
        case .note: return "note.text"
        }
    }

    var colorHex: String {
        switch self {
        case .login: return "A855F7"
        case .passkey: return "06B6D4"
        case .wifi: return "3B82F6"
        case .totp: return "10B981"
        case .note: return "F59E0B"
        }
    }
}

nonisolated struct PasswordVaultEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var username: String
    var password: String
    var urlString: String = ""
    var totpSecret: String = ""
    var notes: String = ""
    var category: VaultCredentialCategory = .login
    var tags: [String] = []
    var isFavorite: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var itemKind: PasswordVaultItemKind = .login
    var wifiSSID: String = ""
    var wifiSecurity: String = "WPA2/WPA3"
    var passkeyRelyingParty: String = ""
    var passkeyCredentialId: String = ""
    var recoveryCodes: String = ""
    var sharedGroupName: String = ""
    var totpDigits: Int? = nil
    var totpPeriod: TimeInterval? = nil
    var deletedAt: Date? = nil

    init(
        id: UUID = UUID(),
        title: String,
        username: String,
        password: String,
        urlString: String = "",
        totpSecret: String = "",
        notes: String = "",
        category: VaultCredentialCategory = .login,
        tags: [String] = [],
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        itemKind: PasswordVaultItemKind = .login,
        wifiSSID: String = "",
        wifiSecurity: String = "WPA2/WPA3",
        passkeyRelyingParty: String = "",
        passkeyCredentialId: String = "",
        recoveryCodes: String = "",
        sharedGroupName: String = "",
        totpDigits: Int? = nil,
        totpPeriod: TimeInterval? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.username = username
        self.password = password
        self.urlString = urlString
        self.totpSecret = totpSecret
        self.notes = notes
        self.category = category
        self.tags = tags
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.itemKind = itemKind
        self.wifiSSID = wifiSSID
        self.wifiSecurity = wifiSecurity
        self.passkeyRelyingParty = passkeyRelyingParty
        self.passkeyCredentialId = passkeyCredentialId
        self.recoveryCodes = recoveryCodes
        self.sharedGroupName = sharedGroupName
        self.totpDigits = totpDigits
        self.totpPeriod = totpPeriod
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        self.password = try c.decodeIfPresent(String.self, forKey: .password) ?? ""
        self.urlString = try c.decodeIfPresent(String.self, forKey: .urlString) ?? ""
        self.totpSecret = try c.decodeIfPresent(String.self, forKey: .totpSecret) ?? ""
        self.notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        self.category = try c.decodeIfPresent(VaultCredentialCategory.self, forKey: .category) ?? .login
        self.tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        self.isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.itemKind = try c.decodeIfPresent(PasswordVaultItemKind.self, forKey: .itemKind) ?? .login
        self.wifiSSID = try c.decodeIfPresent(String.self, forKey: .wifiSSID) ?? ""
        self.wifiSecurity = try c.decodeIfPresent(String.self, forKey: .wifiSecurity) ?? "WPA2/WPA3"
        self.passkeyRelyingParty = try c.decodeIfPresent(String.self, forKey: .passkeyRelyingParty) ?? ""
        self.passkeyCredentialId = try c.decodeIfPresent(String.self, forKey: .passkeyCredentialId) ?? ""
        self.recoveryCodes = try c.decodeIfPresent(String.self, forKey: .recoveryCodes) ?? ""
        self.sharedGroupName = try c.decodeIfPresent(String.self, forKey: .sharedGroupName) ?? ""
        self.totpDigits = try c.decodeIfPresent(Int.self, forKey: .totpDigits)
        self.totpPeriod = try c.decodeIfPresent(TimeInterval.self, forKey: .totpPeriod)
        self.deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
    }

    var isDeleted: Bool { deletedAt != nil }

    func daysUntilPermanentDeletion(now: Date = Date()) -> Int {
        guard let deletedAt else { return 30 }
        let daysPassed = Int(floor(now.timeIntervalSince(deletedAt) / 86_400))
        return max(0, min(30, 30 - daysPassed))
    }

    var hasTOTP: Bool {
        !totpSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var effectiveTOTPPeriod: TimeInterval {
        let p = totpPeriod ?? TOTP.period
        return p > 0 ? p : TOTP.period
    }

    var effectiveTOTPDigits: Int {
        let d = totpDigits ?? TOTP.digits
        return (6...8).contains(d) ? d : TOTP.digits
    }

    func liveTOTPCode(at date: Date = Date()) -> String? {
        guard hasTOTP else { return nil }
        return TOTP.code(secret: totpSecret, digits: effectiveTOTPDigits, period: effectiveTOTPPeriod, at: date)
    }

    func totpSecondsRemaining(at date: Date = Date()) -> Int {
        let p = Int(effectiveTOTPPeriod)
        guard p > 0 else { return 30 }
        return p - (Int(date.timeIntervalSince1970) % p)
    }

    var otpauthURL: URL? {
        let cleaned = totpSecret.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard !cleaned.isEmpty else { return nil }
        let issuer = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Account" : title.trimmingCharacters(in: .whitespacesAndNewlines)
        let acct = username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? issuer : username.trimmingCharacters(in: .whitespacesAndNewlines)
        return TOTP.provisioningURL(secret: cleaned, account: acct, issuer: issuer)
    }

    var wifiQRString: String? {
        let ssid = wifiSSID.isEmpty ? title : wifiSSID
        guard itemKind == .wifi, !ssid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        func escape(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: ";", with: "\\;")
                .replacingOccurrences(of: ",", with: "\\,")
                .replacingOccurrences(of: ":", with: "\\:")
        }
        let sec = wifiSecurity.uppercased().contains("WEP") ? "WEP" : (wifiSecurity.uppercased().contains("OPEN") || password.isEmpty ? "nopass" : "WPA")
        return "WIFI:T:\(sec);S:\(escape(ssid));P:\(escape(password));;"
    }

    static func parseOtpauthDetailed(_ uri: String) -> (secret: String, title: String?, username: String?, digits: Int, period: TimeInterval)? {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("otpauth://"),
              let components = URLComponents(string: trimmed),
              let rawSecret = components.queryItems?.first(where: { $0.name.lowercased() == "secret" })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawSecret.isEmpty else {
            return nil
        }
        let secret = rawSecret.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
        guard !secret.isEmpty else { return nil }
        let issuerQuery = components.queryItems?.first(where: { $0.name.lowercased() == "issuer" })?.value?
            .removingPercentEncoding
        let label = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).removingPercentEncoding ?? ""
        let parts = label.split(separator: ":", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        let labelIssuer = parts.count == 2 ? parts[0] : nil
        let labelUser = parts.count == 2 ? parts[1] : (parts.first?.isEmpty == false ? parts.first : nil)
        let digitsVal = components.queryItems?.first(where: { $0.name.lowercased() == "digits" })?.value.flatMap(Int.init) ?? TOTP.digits
        let periodVal = components.queryItems?.first(where: { $0.name.lowercased() == "period" })?.value.flatMap(TimeInterval.init) ?? TOTP.period
        return (secret, issuerQuery ?? labelIssuer, labelUser, (6...8).contains(digitsVal) ? digitsVal : TOTP.digits, periodVal > 0 ? periodVal : TOTP.period)
    }

    static func parseOtpauth(_ uri: String) -> (secret: String, title: String?, username: String?)? {
        guard let detailed = parseOtpauthDetailed(uri) else { return nil }
        return (detailed.secret, detailed.title, detailed.username)
    }

    static func inferredCategory(title: String, url: String = "") -> VaultCredentialCategory {
        let lower = "\(title) \(url)".lowercased()
        if lower.contains("bank") || lower.contains("scotia") || lower.contains("koho") || lower.contains("rbc") || lower.contains("td") || lower.contains("chase") || lower.contains("wealthsimple") || lower.contains("bmo") || lower.contains("cibc") || lower.contains("amex") {
            return .banking
        }
        if lower.contains("mail") || lower.contains("gmail") || lower.contains("outlook") || lower.contains("icloud") || lower.contains("proton") || lower.contains("yahoo") {
            return .email
        }
        if lower.contains("amazon") || lower.contains("shop") || lower.contains("walmart") || lower.contains("costco") {
            return .shopping
        }
        if lower.contains("cra") || lower.contains("canada.ca") || lower.contains("serviceontario") || lower.contains("irs") || lower.contains("gov") {
            return .government
        }
        if lower.contains("microsoft") || lower.contains("github") || lower.contains("slack") || lower.contains("jira") || lower.contains("okta") || lower.contains("office") {
            return .work
        }
        return .login
    }

    /// Decodes Google/Microsoft-compatible `otpauth-migration://offline?data=...` batch QR URIs in pure Swift.
    static func parseOtpauthMigration(_ uri: String) -> [PasswordVaultEntry] {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("otpauth-migration://"),
              let components = URLComponents(string: trimmed),
              let rawParam = components.queryItems?.first(where: { $0.name.lowercased() == "data" })?.value else {
            return []
        }

        let decodedParam = rawParam.removingPercentEncoding ?? rawParam
        var b64 = decodedParam
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .replacingOccurrences(of: " ", with: "+")
        let remainder = b64.count % 4
        if remainder > 0 { b64 += String(repeating: "=", count: 4 - remainder) }
        guard let payloadData = Data(base64Encoded: b64) else { return [] }

        let bytes = Array(payloadData)
        func readVarint(at index: inout Int, limit: Int) -> UInt64? {
            var value: UInt64 = 0
            var shift = 0
            while index < limit {
                let b = bytes[index]
                index += 1
                value |= UInt64(b & 0x7F) << shift
                if (b & 0x80) == 0 { return value }
                shift += 7
                if shift >= 64 { return nil }
            }
            return nil
        }

        func skipField(wireType: UInt64, at index: inout Int, limit: Int) -> Bool {
            switch wireType {
            case 0:
                return readVarint(at: &index, limit: limit) != nil
            case 1:
                guard index + 8 <= limit else { return false }
                index += 8
                return true
            case 2:
                guard let len = readVarint(at: &index, limit: limit) else { return false }
                let next = index + Int(len)
                guard next <= limit else { return false }
                index = next
                return true
            case 5:
                guard index + 4 <= limit else { return false }
                index += 4
                return true
            default:
                return false
            }
        }

        func parseOtpParameters(start: Int, end: Int) -> PasswordVaultEntry? {
            var idx = start
            var secretBytes = Data()
            var name = ""
            var issuer = ""
            var digitsCode: UInt64 = 1

            while idx < end {
                guard let tag = readVarint(at: &idx, limit: end) else { break }
                let fieldNumber = tag >> 3
                let wireType = tag & 0x07
                switch (fieldNumber, wireType) {
                case (1, 2):
                    guard let len = readVarint(at: &idx, limit: end), idx + Int(len) <= end else { return nil }
                    secretBytes = Data(bytes[idx..<(idx + Int(len))])
                    idx += Int(len)
                case (2, 2):
                    guard let len = readVarint(at: &idx, limit: end), idx + Int(len) <= end else { return nil }
                    name = String(decoding: bytes[idx..<(idx + Int(len))], as: UTF8.self)
                    idx += Int(len)
                case (3, 2):
                    guard let len = readVarint(at: &idx, limit: end), idx + Int(len) <= end else { return nil }
                    issuer = String(decoding: bytes[idx..<(idx + Int(len))], as: UTF8.self)
                    idx += Int(len)
                case (5, 0):
                    digitsCode = readVarint(at: &idx, limit: end) ?? 1
                default:
                    if !skipField(wireType: wireType, at: &idx, limit: end) { idx = end }
                }
            }

            guard !secretBytes.isEmpty else { return nil }
            let secret = Base32.encode(secretBytes)
            guard !secret.isEmpty else { return nil }

            let nameParts = name.split(separator: ":", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            let parsedIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackTitle = nameParts.count == 2 ? nameParts[0] : ""
            let accountName = nameParts.count == 2 ? nameParts[1] : (nameParts.first ?? "")
            let finalTitle = !parsedIssuer.isEmpty ? parsedIssuer : (!fallbackTitle.isEmpty ? fallbackTitle : (!accountName.isEmpty ? accountName : "2FA Code"))
            let digits = (digitsCode == 2 || digitsCode == 8) ? 8 : 6

            return PasswordVaultEntry(
                title: finalTitle,
                username: accountName,
                password: "",
                totpSecret: secret,
                category: inferredCategory(title: finalTitle),
                itemKind: .totp,
                totpDigits: digits,
                totpPeriod: TOTP.period
            )
        }

        var results: [PasswordVaultEntry] = []
        var cursor = 0
        while cursor < bytes.count {
            guard let tag = readVarint(at: &cursor, limit: bytes.count) else { break }
            let fieldNumber = tag >> 3
            let wireType = tag & 0x07
            if fieldNumber == 1, wireType == 2 {
                guard let len = readVarint(at: &cursor, limit: bytes.count), cursor + Int(len) <= bytes.count else { break }
                let msgEnd = cursor + Int(len)
                if let entry = parseOtpParameters(start: cursor, end: msgEnd) {
                    results.append(entry)
                }
                cursor = msgEnd
            } else {
                if !skipField(wireType: wireType, at: &cursor, limit: bytes.count) { break }
            }
        }
        return results
    }

    /// Accepts a raw Base32 setup key (e.g. from Microsoft Authenticator / 2FA setup) and wraps it as a live TOTP item.
    static func parseStandaloneSecret(_ raw: String, fallbackTitle: String = "2FA Verification Code") -> PasswordVaultEntry? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let parsed = parseOtpauthDetailed(trimmed) {
            let title = parsed.title ?? fallbackTitle
            return PasswordVaultEntry(
                title: title,
                username: parsed.username ?? "",
                password: "",
                totpSecret: parsed.secret,
                category: inferredCategory(title: title),
                itemKind: .totp,
                totpDigits: parsed.digits,
                totpPeriod: parsed.period
            )
        }
        let cleaned = trimmed.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
        let base32Chars = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        guard cleaned.count >= 8, cleaned.allSatisfy({ base32Chars.contains($0) }), Base32.decode(cleaned) != nil else {
            return nil
        }
        return PasswordVaultEntry(
            title: fallbackTitle,
            username: "",
            password: "",
            totpSecret: cleaned,
            category: inferredCategory(title: fallbackTitle),
            itemKind: .totp,
            totpDigits: TOTP.digits,
            totpPeriod: TOTP.period
        )
    }

    /// Parses standard Wi-Fi QR payloads (`WIFI:T:WPA;S:Network;P:Secret;H:false;;`) with backslash unescaping.
    static func parseWiFiQR(_ raw: String) -> PasswordVaultEntry? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.uppercased().hasPrefix("WIFI:") else { return nil }
        let body = String(trimmed.dropFirst(5))

        var fields: [String: String] = [:]
        var keyBuf = ""
        var valBuf = ""
        var readingKey = true
        var escaped = false

        for ch in body {
            if escaped {
                if readingKey { keyBuf.append(ch) } else { valBuf.append(ch) }
                escaped = false
                continue
            }
            if ch == "\\" {
                escaped = true
                continue
            }
            if readingKey && ch == ":" {
                readingKey = false
                continue
            }
            if !readingKey && ch == ";" {
                let k = keyBuf.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if !k.isEmpty { fields[k] = valBuf }
                keyBuf = ""
                valBuf = ""
                readingKey = true
                continue
            }
            if readingKey { keyBuf.append(ch) } else { valBuf.append(ch) }
        }
        if !readingKey {
            let k = keyBuf.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if !k.isEmpty { fields[k] = valBuf }
        }

        let ssid = (fields["S"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ssid.isEmpty else { return nil }
        let pass = fields["P"] ?? ""
        let rawType = (fields["T"] ?? "WPA").uppercased()
        let security: String
        if rawType.contains("WEP") {
            security = "WEP"
        } else if rawType.contains("NOPASS") || rawType.contains("OPEN") || rawType.isEmpty && pass.isEmpty {
            security = "Open"
        } else if rawType.contains("WPA2") && !rawType.contains("WPA3") {
            security = "WPA2"
        } else {
            security = "WPA2/WPA3"
        }
        let hidden = (fields["H"] ?? "").lowercased() == "true"

        return PasswordVaultEntry(
            title: ssid,
            username: "",
            password: pass,
            notes: hidden ? "Hidden Wi-Fi Network" : "",
            category: .other,
            tags: ["Wi-Fi"],
            itemKind: .wifi,
            wifiSSID: ssid,
            wifiSecurity: security
        )
    }

    /// Parses copied router/Wi-Fi info blocks (`SSID: ...` / `Password: ...` / `Security: ...`) or multi-line `WIFI:` QRs.
    static func parseWiFiTextBlock(_ raw: String) -> [PasswordVaultEntry] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }

        var results: [PasswordVaultEntry] = []
        for line in lines {
            if let qr = parseWiFiQR(line) {
                results.append(qr)
            }
        }
        if !results.isEmpty { return results }

        var currentSSID = ""
        var currentPass = ""
        var currentSec = "WPA2/WPA3"
        var currentTitle = ""
        var sawSSIDKey = false

        func flushBlock() {
            let ssid = currentSSID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !ssid.isEmpty, sawSSIDKey else {
                currentSSID = ""; currentPass = ""; currentSec = "WPA2/WPA3"; currentTitle = ""; sawSSIDKey = false
                return
            }
            let title = currentTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ssid : currentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            results.append(PasswordVaultEntry(
                title: title,
                username: "",
                password: currentPass,
                category: .other,
                tags: ["Wi-Fi"],
                itemKind: .wifi,
                wifiSSID: ssid,
                wifiSecurity: currentSec
            ))
            currentSSID = ""; currentPass = ""; currentSec = "WPA2/WPA3"; currentTitle = ""; sawSSIDKey = false
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line == "---" {
                flushBlock()
                continue
            }
            let separators: [Character] = [":", "="]
            guard let sepIdx = line.firstIndex(where: { separators.contains($0) }) else { continue }
            let key = String(line[..<sepIdx]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let val = String(line[line.index(after: sepIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }

            if ["ssid", "network name", "network", "wifi", "wi-fi", "wifi name", "wi-fi name", "wlan"].contains(key) {
                if sawSSIDKey && !currentSSID.isEmpty { flushBlock() }
                currentSSID = val
                sawSSIDKey = true
            } else if ["password", "pass", "wifi password", "wi-fi password", "psk", "passphrase", "network key", "key"].contains(key) {
                currentPass = val
            } else if ["security", "encryption", "auth", "type"].contains(key) {
                let u = val.uppercased()
                if u.contains("WEP") { currentSec = "WEP" }
                else if u.contains("OPEN") || u.contains("NONE") || u.contains("NOPASS") { currentSec = "Open" }
                else if u == "WPA2" { currentSec = "WPA2" }
                else { currentSec = "WPA2/WPA3" }
            } else if ["name", "title", "location", "router"].contains(key) {
                currentTitle = val
            }
        }
        flushBlock()
        return results
    }

    var domainLabel: String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return passkeyRelyingParty }
        if let url = URL(string: trimmed.contains("://") ? trimmed : "https://\(trimmed)"),
           let host = url.host {
            return host.replacingOccurrences(of: "www.", with: "")
        }
        return trimmed
    }

    var strengthScore: Int {
        if itemKind == .passkey { return 100 }
        return PasswordVaultHealth.strengthScore(for: password)
    }

    var isWeak: Bool {
        if itemKind == .passkey || itemKind == .note || itemKind == .totp { return false }
        return strengthScore < 60
    }

    func isAged(now: Date = Date()) -> Bool {
        if itemKind == .passkey { return false }
        return now.timeIntervalSince(updatedAt) > 180 * 86_400
    }
}

nonisolated struct PasswordCSVImportSummary: Equatable, Sendable {
    var parsedTotal: Int
    var added: Int
    var skippedDuplicates: Int
    var withTOTPCount: Int
    var wifiCount: Int = 0
}

nonisolated struct PasswordImportPreview: Equatable, Sendable {
    var entries: [PasswordVaultEntry]
    var parsedTotal: Int
    var loginCount: Int
    var totpCount: Int
    var wifiCount: Int = 0
    var duplicateCount: Int
    var sourceLabel: String
}

// MARK: - Password Strength & Security Health

nonisolated enum PasswordVaultHealth {
    static func strengthScore(for password: String) -> Int {
        guard !password.isEmpty else { return 0 }
        var score = 0
        if password.count >= 8 { score += 20 }
        if password.count >= 12 { score += 20 }
        if password.count >= 16 { score += 15 }
        if password.contains(where: \.isUppercase) { score += 10 }
        if password.contains(where: \.isLowercase) { score += 10 }
        if password.contains(where: \.isNumber) { score += 10 }
        if password.contains(where: { !$0.isLetter && !$0.isNumber && !$0.isWhitespace }) { score += 15 }

        let lower = password.lowercased()
        let common = ["password", "123456", "qwerty", "letmein", "welcome", "admin", "budget", "iloveyou"]
        if common.contains(where: { lower.contains($0) }) {
            score = min(score, 25)
        }
        return min(100, max(0, score))
    }

    static func estimatedEntropyBits(for password: String) -> Double {
        guard !password.isEmpty else { return 0 }
        var charset = 0
        if password.contains(where: \.isLowercase) { charset += 26 }
        if password.contains(where: \.isUppercase) { charset += 26 }
        if password.contains(where: \.isNumber) { charset += 10 }
        if password.contains(where: { !$0.isLetter && !$0.isNumber && !$0.isWhitespace }) { charset += 32 }
        if password.contains(where: \.isWhitespace) { charset += 1 }
        return Double(password.count) * log2(Double(max(1, charset)))
    }
}

nonisolated struct PasswordHealthSummary: Equatable, Sendable {
    var totalCount: Int
    var overallScore: Int
    var weakIds: Set<UUID>
    var reusedIds: Set<UUID>
    var agedIds: Set<UUID>
    var missing2FABankingIds: Set<UUID>

    static func analyze(_ entries: [PasswordVaultEntry], now: Date = Date()) -> PasswordHealthSummary {
        let active = entries.filter { !$0.isDeleted }
        guard !active.isEmpty else {
            return PasswordHealthSummary(totalCount: 0, overallScore: 100, weakIds: [], reusedIds: [], agedIds: [], missing2FABankingIds: [])
        }
        let weakIds = Set(active.filter(\.isWeak).map(\.id))
        let grouped = Dictionary(grouping: active.filter { !$0.password.isEmpty && $0.itemKind == .login }, by: \.password)
        let reusedIds = Set(grouped.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        let agedIds = Set(active.filter { $0.isAged(now: now) }.map(\.id))
        let missing2FA = Set(active.filter { ($0.category == .banking || $0.category == .cards) && !$0.hasTOTP && $0.itemKind == .login }.map(\.id))

        let perEntry = active.map { entry -> Double in
            var s = Double(entry.strengthScore)
            if reusedIds.contains(entry.id) { s -= 30 }
            if agedIds.contains(entry.id) { s -= 10 }
            if missing2FA.contains(entry.id) { s -= 10 }
            return max(0, min(100, s))
        }
        let avg = Int((perEntry.reduce(0, +) / Double(active.count)).rounded())
        return PasswordHealthSummary(
            totalCount: active.count,
            overallScore: avg,
            weakIds: weakIds,
            reusedIds: reusedIds,
            agedIds: agedIds,
            missing2FABankingIds: missing2FA
        )
    }
}

// MARK: - Generator

nonisolated enum PasswordVaultGenerator {
    private static let words = [
        "amber", "atlas", "birch", "cedar", "cobalt", "coral", "dawn", "dune", "ember", "falcon",
        "fern", "fjord", "glacier", "harbor", "horizon", "ivory", "jade", "kestrel", "lapis", "lunar",
        "maple", "meadow", "mistral", "nebula", "obsidian", "olive", "onyx", "orchid", "pearl", "quartz",
        "raven", "ridge", "river", "sable", "saffron", "sequoia", "silver", "solstice", "spruce", "summit",
        "topaz", "tundra", "velvet", "verge", "willow", "zenith"
    ]

    static func generatePassword(length: Int = 20, uppercase: Bool = true, lowercase: Bool = true, numbers: Bool = true, symbols: Bool = true) -> String {
        let clamped = min(max(length, 8), 64)
        var pools: [String] = []
        if uppercase { pools.append("ABCDEFGHJKLMNPQRSTUVWXYZ") }
        if lowercase { pools.append("abcdefghijkmnopqrstuvwxyz") }
        if numbers { pools.append("23456789") }
        if symbols { pools.append("!@#$%^&*-_+=") }
        if pools.isEmpty { pools = ["abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"] }

        var chars: [Character] = pools.compactMap { pool in
            randomElement(in: Array(pool))
        }
        let all = Array(pools.joined())
        while chars.count < clamped {
            if let next = randomElement(in: all) { chars.append(next) }
        }
        for i in stride(from: chars.count - 1, through: 1, by: -1) {
            let j = randomIndex(upperBound: i + 1)
            chars.swapAt(i, j)
        }
        return String(chars.prefix(clamped))
    }

    static func generatePassphrase(wordCount: Int = 4, separator: String = "-", includeNumber: Bool = true) -> String {
        let count = min(max(wordCount, 3), 8)
        var picked = (0..<count).compactMap { _ in randomElement(in: words)?.capitalized }
        if includeNumber, !picked.isEmpty {
            let n = randomIndex(upperBound: 90) + 10
            picked[0] += "\(n)"
        }
        return picked.joined(separator: separator)
    }

    private static func randomIndex(upperBound: Int) -> Int {
        guard upperBound > 1 else { return 0 }
        var bytes = [UInt8](repeating: 0, count: 4)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let value = bytes.withUnsafeBytes { $0.load(as: UInt32.self) }
        return Int(value) % upperBound
    }

    private static func randomElement<T>(in array: [T]) -> T? {
        guard !array.isEmpty else { return nil }
        return array[randomIndex(upperBound: array.count)]
    }
}

// MARK: - Encrypted AES-256-GCM Password Vault Store

@MainActor
final class PasswordVaultStore: ObservableObject {
    static let shared = PasswordVaultStore()

    @Published private(set) var entries: [PasswordVaultEntry] = []
    @Published private(set) var isUnlocked = false
    @Published var lastError: String?
    @Published private(set) var breachedIds: Set<UUID> = []
    @Published private(set) var breachCounts: [UUID: Int] = [:]
    @Published private(set) var breachScanDate: Date? = nil
    @Published private(set) var isScanningBreaches = false

    private var activeProfileId: UUID?
    private let keyAccount = "h2-pwvault-master-key-v1"

    private func vaultKeychainAccount(for profileId: UUID?) -> String {
        "h2-pwvault-data-\(profileId?.uuidString ?? "shared")"
    }

    func switchProfile(_ profileId: UUID?) {
        guard activeProfileId != profileId else { return }
        activeProfileId = profileId
        lock()
        loadIfAuthorized()
    }

    func lock() {
        isUnlocked = false
        entries = []
        breachedIds = []
        breachCounts = [:]
    }

    func unlock(profileId: UUID? = nil) async -> Bool {
        if let profileId { activeProfileId = profileId }
        lastError = nil
        let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: "Unlock BUDget Password Vault")
        guard outcome.succeeded else {
            lastError = outcome.failureMessage ?? "Could not unlock password vault."
            return false
        }
        isUnlocked = true
        loadIfAuthorized()
        return true
    }

    /// Marks vault unlocked when dual authentication (Face ID + Vault PIN) succeeded in UI.
    func markUnlockedAfterDualAuth(profileId: UUID? = nil) {
        if let profileId { activeProfileId = profileId }
        lastError = nil
        isUnlocked = true
        loadIfAuthorized()
    }

    var activeEntries: [PasswordVaultEntry] {
        entries.filter { !$0.isDeleted }
    }

    var deletedEntries: [PasswordVaultEntry] {
        entries.filter(\.isDeleted)
            .sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    func loadIfAuthorized() {
        guard isUnlocked else { return }
        guard let sealedData = PrivateKeychain.read(vaultKeychainAccount(for: activeProfileId)) else {
            entries = []
            return
        }
        do {
            let key = try loadOrCreateMasterKey()
            let box = try AES.GCM.SealedBox(combined: sealedData)
            let decrypted = try AES.GCM.open(box, using: key)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let now = Date()
            var loaded = try decoder.decode([PasswordVaultEntry].self, from: decrypted)
            let beforePurge = loaded.count
            loaded.removeAll { guard let d = $0.deletedAt else { return false }; return now.timeIntervalSince(d) >= 30 * 86_400 }
            entries = loaded.sorted { ($0.isFavorite ? 0 : 1, $0.title.lowercased()) < ($1.isFavorite ? 0 : 1, $1.title.lowercased()) }
            if loaded.count != beforePurge { saveVault() }
            let audit = PasswordHealthSummary.analyze(entries)
            BudgetSharedBridge.setVaultMetrics(count: audit.totalCount, healthScore: audit.overallScore)
        } catch {
            lastError = "Unable to decrypt password vault."
            entries = []
        }
    }

    func addOrUpdate(_ entry: PasswordVaultEntry) {
        var copy = entry
        copy.updatedAt = Date()
        if let idx = entries.firstIndex(where: { $0.id == copy.id }) {
            entries[idx] = copy
        } else {
            entries.insert(copy, at: 0)
        }
        saveVault()
    }

    func delete(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        if entries[idx].isDeleted {
            entries.remove(at: idx)
        } else {
            entries[idx].deletedAt = Date()
            entries[idx].isFavorite = false
        }
        saveVault()
    }

    func restore(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].deletedAt = nil
        entries[idx].updatedAt = Date()
        saveVault()
    }

    func permanentlyDelete(id: UUID) {
        entries.removeAll { $0.id == id }
        saveVault()
    }

    func emptyTrash() {
        entries.removeAll(where: \.isDeleted)
        saveVault()
    }

    func toggleFavorite(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].isFavorite.toggle()
        saveVault()
    }

    var healthSummary: PasswordHealthSummary {
        PasswordHealthSummary.analyze(entries)
    }

    /// Runs an opt-in HaveIBeenPwned k-anonymity check (only the 5-hex SHA-1 prefix leaves the device).
    func scanForBreachesOptIn() async {
        guard isUnlocked, !isScanningBreaches else { return }
        isScanningBreaches = true
        defer { isScanningBreaches = false }

        let targets = activeEntries.filter { $0.itemKind == .login && !$0.password.isEmpty }
        var hashesByEntry: [(UUID, String)] = []
        var uniquePrefixes: Set<String> = []
        for entry in targets {
            let hash = HIBPBreachChecker.sha1Hex(entry.password)
            hashesByEntry.append((entry.id, hash))
            uniquePrefixes.insert(String(hash.prefix(5)))
        }

        var prefixResponses: [String: String] = [:]
        for prefix in uniquePrefixes {
            if let response = await HIBPBreachChecker.fetchRange(prefix: prefix) {
                prefixResponses[prefix] = response
            }
        }

        var foundIds: Set<UUID> = []
        var foundCounts: [UUID: Int] = [:]
        for (id, hash) in hashesByEntry {
            let prefix = String(hash.prefix(5))
            if let body = prefixResponses[prefix] {
                let count = HIBPBreachChecker.parseRangeResponse(body, fullSHA1Hex: hash)
                if count > 0 {
                    foundIds.insert(id)
                    foundCounts[id] = count
                }
            }
        }
        breachedIds = foundIds
        breachCounts = foundCounts
        breachScanDate = Date()
    }

    /// Generates a formatted Passkey & Recovery Kit document for printing or offline backup.
    func recoveryKitMarkdown(includeSecrets: Bool = false) -> String {
        var lines: [String] = [
            "# BUDget Passkey & Recovery Kit",
            "Generated: \(Date().formatted(date: .abbreviated, time: .shortened))",
            ""
        ]

        let passkeys = activeEntries.filter { $0.itemKind == .passkey }
        lines.append("## Passkeys (\(passkeys.count))")
        if passkeys.isEmpty {
            lines.append("- None stored")
        } else {
            for pk in passkeys {
                let rp = pk.passkeyRelyingParty.isEmpty ? pk.domainLabel : pk.passkeyRelyingParty
                lines.append("- **\(pk.title)** | RP: \(rp) | Account: \(pk.username.isEmpty ? "n/a" : pk.username)")
                if !pk.passkeyCredentialId.isEmpty {
                    lines.append("  Credential ID: `\(pk.passkeyCredentialId)`")
                }
            }
        }

        lines.append("")
        let totps = activeEntries.filter { $0.hasTOTP }
        lines.append("## 2FA Authenticator Accounts (\(totps.count))")
        if totps.isEmpty {
            lines.append("- None stored")
        } else {
            for item in totps {
                lines.append("- **\(item.title)** (\(item.username.isEmpty ? item.domainLabel : item.username))")
                if includeSecrets, let uri = item.otpauthURL?.absoluteString {
                    lines.append("  URI: `\(uri)`")
                }
            }
        }

        lines.append("")
        let withRecovery = activeEntries.filter { !$0.recoveryCodes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        lines.append("## Backup Recovery Codes (\(withRecovery.count))")
        if withRecovery.isEmpty {
            lines.append("- None stored")
        } else {
            for item in withRecovery {
                lines.append("### \(item.title) (\(item.username))")
                if includeSecrets {
                    lines.append(item.recoveryCodes)
                } else {
                    lines.append("_[Hidden — toggle 'Include Secrets' to reveal recovery codes]_")
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func detectDelimiterStatic(headerLine: String) -> Character {
        let candidates: [Character] = ["\t", ";", ","]
        var best: Character = ","
        var bestCount = 0
        for delim in candidates {
            let count = headerLine.filter { $0 == delim }.count
            if count > bestCount {
                bestCount = count
                best = delim
            }
        }
        return bestCount > 0 ? best : ","
    }

    /// Parses Apple Passwords, Chrome, Edge, 1Password, Bitwarden, Microsoft Authenticator, and Wi-Fi CSV/TSV exports cleanly in memory.
    static func parseCSV(_ rawCSV: String) -> [PasswordVaultEntry] {
        let normalized = rawCSV
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rows = splitCSVRowsStatic(normalized)
        guard !rows.isEmpty else { return [] }

        let delimiter = detectDelimiterStatic(headerLine: rows[0])
        var titleCol = 0
        var issuerCol: Int? = nil
        var urlCol = 1
        var userCol = 2
        var passCol = 3
        var notesCol = 4
        var otpCol: Int? = 5
        var ssidCol: Int? = nil
        var securityCol: Int? = nil
        var startIndex = 0

        let headerCols = parseCSVLineStatic(rows[0], delimiter: delimiter)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

        let knownHeaders: Set<String> = [
            "title", "name", "service", "account", "site", "label", "issuer",
            "url", "website", "login_uri", "urls", "origin",
            "username", "login_username", "email", "user", "accountname", "account_name", "login",
            "password", "login_password", "pass", "wifi_password", "psk", "passphrase",
            "ssid", "wifi", "wi-fi", "network", "network_name", "network name", "security", "encryption",
            "otpauth", "login_totp", "totp", "otp", "2fa", "secret", "totp_secret", "totp secret", "verification code", "verification_code"
        ]
        if headerCols.contains(where: { knownHeaders.contains($0) }) {
            startIndex = 1
            titleCol = headerCols.firstIndex(where: {
                ["title", "name", "service", "site", "label"].contains($0)
            }) ?? headerCols.firstIndex(where: { $0 == "issuer" || $0 == "account" }) ?? 0
            issuerCol = headerCols.firstIndex(where: { $0 == "issuer" || $0 == "service" })
            urlCol = headerCols.firstIndex(where: { ["url", "website", "login_uri", "urls", "origin"].contains($0) }) ?? 1
            userCol = headerCols.firstIndex(where: { ["username", "login_username", "email", "user", "accountname", "account_name", "account", "login"].contains($0) }) ?? 2
            passCol = headerCols.firstIndex(where: { ["password", "login_password", "pass", "wifi_password", "psk", "passphrase"].contains($0) }) ?? 3
            notesCol = headerCols.firstIndex(where: { ["notes", "note", "extra"].contains($0) }) ?? 4
            otpCol = headerCols.firstIndex(where: {
                ["otpauth", "login_totp", "totp", "otp", "2fa", "secret", "totp_secret", "totp secret", "verification code", "verification_code"].contains($0)
            })
            ssidCol = headerCols.firstIndex(where: {
                ["ssid", "wifi", "wi-fi", "network", "network_name", "network name"].contains($0)
            })
            securityCol = headerCols.firstIndex(where: {
                ["security", "encryption"].contains($0)
            })
        }

        var parsed: [PasswordVaultEntry] = []
        for index in startIndex..<rows.count {
            let line = rows[index]
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if trimmed.uppercased().hasPrefix("WIFI:"), let wifiEntry = PasswordVaultEntry.parseWiFiQR(trimmed) {
                parsed.append(wifiEntry)
                continue
            }

            if trimmed.lowercased().hasPrefix("otpauth-migration://") {
                parsed.append(contentsOf: PasswordVaultEntry.parseOtpauthMigration(trimmed))
                continue
            }

            if trimmed.lowercased().hasPrefix("otpauth://"), let totp = PasswordVaultEntry.parseOtpauthDetailed(trimmed) {
                let resolvedTitle = totp.title ?? "2FA Code"
                parsed.append(PasswordVaultEntry(
                    title: resolvedTitle,
                    username: totp.username ?? "",
                    password: "",
                    totpSecret: totp.secret,
                    category: PasswordVaultEntry.inferredCategory(title: resolvedTitle),
                    itemKind: .totp,
                    totpDigits: totp.digits,
                    totpPeriod: totp.period
                ))
                continue
            }

            let cols = parseCSVLineStatic(line, delimiter: delimiter)
            if cols.count == 1, let single = PasswordVaultEntry.parseStandaloneSecret(trimmed) {
                parsed.append(single)
                continue
            }
            guard cols.count >= 2 else { continue }

            func col(_ idx: Int) -> String { idx < cols.count ? cols[idx] : "" }
            // Handle 2-column Authenticator CSV (`Service,Base32Secret`) or 3-column (`Issuer,Account,Secret`) without headers
            if startIndex == 0, cols.count <= 3 {
                let lastCol = cols.last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if PasswordVaultEntry.parseStandaloneSecret(lastCol) != nil {
                    let t = cols[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    let u = cols.count == 3 ? cols[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                    if let otpParsed = PasswordVaultEntry.parseOtpauthDetailed(lastCol) {
                        let resolvedTitle = t.isEmpty ? (otpParsed.title ?? "2FA Code") : t
                        parsed.append(PasswordVaultEntry(
                            title: resolvedTitle,
                            username: u.isEmpty ? (otpParsed.username ?? "") : u,
                            password: "",
                            totpSecret: otpParsed.secret,
                            category: PasswordVaultEntry.inferredCategory(title: resolvedTitle),
                            itemKind: .totp,
                            totpDigits: otpParsed.digits,
                            totpPeriod: otpParsed.period
                        ))
                    } else if let standalone = PasswordVaultEntry.parseStandaloneSecret(lastCol, fallbackTitle: t.isEmpty ? "2FA Code" : t) {
                        var copy = standalone
                        copy.username = u
                        parsed.append(copy)
                    }
                    continue
                }
            }

            let ssidVal = ssidCol.map { col($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let secVal = securityCol.map { col($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let rawTitle = col(titleCol).trimmingCharacters(in: .whitespacesAndNewlines)
            let issuerVal = issuerCol.map { col($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let url = col(urlCol).trimmingCharacters(in: .whitespacesAndNewlines)
            let username = col(userCol).trimmingCharacters(in: .whitespacesAndNewlines)
            let password = col(passCol)
            let notes = col(notesCol)

            if !ssidVal.isEmpty {
                let mappedSec: String = {
                    let u = secVal.uppercased()
                    if u.contains("WEP") { return "WEP" }
                    if u.contains("OPEN") || u.contains("NONE") || (u.isEmpty && password.isEmpty) { return "Open" }
                    if u == "WPA2" { return "WPA2" }
                    return "WPA2/WPA3"
                }()
                let wifiTitle = rawTitle.isEmpty ? ssidVal : rawTitle
                parsed.append(PasswordVaultEntry(
                    title: wifiTitle,
                    username: "",
                    password: password,
                    notes: notes,
                    category: .other,
                    tags: ["Wi-Fi"],
                    itemKind: .wifi,
                    wifiSSID: ssidVal,
                    wifiSecurity: mappedSec
                ))
                continue
            }

            let rawOtp = otpCol.map { col($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            guard !rawTitle.isEmpty || !issuerVal.isEmpty || !url.isEmpty || !rawOtp.isEmpty || !username.isEmpty else { continue }

            var secret = ""
            var totpDigits: Int? = nil
            var totpPeriod: TimeInterval? = nil
            if let otpParsed = PasswordVaultEntry.parseOtpauthDetailed(rawOtp) {
                secret = otpParsed.secret
                totpDigits = otpParsed.digits
                totpPeriod = otpParsed.period
            } else if !rawOtp.isEmpty {
                secret = rawOtp.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
            }

            let baseTitle = rawTitle.isEmpty ? issuerVal : rawTitle
            let title = baseTitle.isEmpty ? (url.isEmpty ? username : url) : baseTitle
            let category = PasswordVaultEntry.inferredCategory(title: title, url: url)
            let kind: PasswordVaultItemKind = (password.isEmpty && !secret.isEmpty) ? .totp : .login

            parsed.append(PasswordVaultEntry(
                title: title,
                username: username,
                password: password,
                urlString: url,
                totpSecret: secret,
                notes: notes,
                category: category,
                itemKind: kind,
                totpDigits: totpDigits,
                totpPeriod: totpPeriod
            ))
        }
        return parsed
    }

    /// Parses Microsoft Authenticator / Edge / 2FAS / Aegis / Bitwarden / Wi-Fi JSON exports cleanly in memory.
    static func parseAuthenticatorJSON(_ rawJSON: String) -> [PasswordVaultEntry] {
        guard let data = rawJSON.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        var objectItems: [[String: Any]] = []
        if let arr = json as? [[String: Any]] {
            objectItems = arr
        } else if let dict = json as? [String: Any] {
            if let networks = dict["wifi"] as? [[String: Any]] {
                objectItems = networks
            } else if let networks = dict["networks"] as? [[String: Any]] {
                objectItems = networks
            } else if let services = dict["services"] as? [[String: Any]] {
                objectItems = services
            } else if let entries = dict["entries"] as? [[String: Any]] {
                objectItems = entries
            } else if let db = dict["db"] as? [String: Any], let entries = db["entries"] as? [[String: Any]] {
                objectItems = entries
            } else if let items = dict["items"] as? [[String: Any]] {
                objectItems = items
            } else if let accounts = dict["accounts"] as? [[String: Any]] {
                objectItems = accounts
            } else if let credentials = dict["credentials"] as? [[String: Any]] {
                objectItems = credentials
            } else if let tokens = dict["tokens"] as? [[String: Any]] {
                objectItems = tokens
            } else {
                objectItems = [dict]
            }
        }

        func stringField(_ dict: [String: Any], keys: [String]) -> String {
            for k in keys {
                if let s = dict[k] as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return s.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            return ""
        }

        var results: [PasswordVaultEntry] = []
        for obj in objectItems {
            let ssid = stringField(obj, keys: ["wifiSSID", "ssid", "network", "networkName"])
            let kindTag = stringField(obj, keys: ["itemKind", "kind", "type"]).lowercased()
            if !ssid.isEmpty || kindTag == "wifi" || kindTag == "wi-fi" {
                let wifiTitle = stringField(obj, keys: ["title", "name"]).isEmpty ? ssid : stringField(obj, keys: ["title", "name"])
                let wifiPass = stringField(obj, keys: ["password", "pass", "psk", "key"])
                let sec = stringField(obj, keys: ["wifiSecurity", "security", "encryption"])
                let notes = stringField(obj, keys: ["notes", "note"])
                let finalSSID = ssid.isEmpty ? wifiTitle : ssid
                if !finalSSID.isEmpty {
                    results.append(PasswordVaultEntry(
                        title: wifiTitle.isEmpty ? finalSSID : wifiTitle,
                        username: "",
                        password: wifiPass,
                        notes: notes,
                        category: .other,
                        tags: ["Wi-Fi"],
                        itemKind: .wifi,
                        wifiSSID: finalSSID,
                        wifiSecurity: sec.isEmpty ? (wifiPass.isEmpty ? "Open" : "WPA2/WPA3") : sec
                    ))
                    continue
                }
            }

            let otpDict = (obj["otp"] as? [String: Any]) ?? (obj["info"] as? [String: Any]) ?? [:]
            let loginDict = (obj["login"] as? [String: Any]) ?? [:]

            var secretRaw = stringField(obj, keys: ["totpSecret", "secret", "totp", "otpauth", "otp"])
            if secretRaw.isEmpty { secretRaw = stringField(otpDict, keys: ["secret", "link", "tokenSecret", "otpauth"]) }
            if secretRaw.isEmpty { secretRaw = stringField(loginDict, keys: ["totp", "secret", "otpauth"]) }

            var title = stringField(obj, keys: ["title", "issuer", "name", "service", "label"])
            if title.isEmpty { title = stringField(otpDict, keys: ["issuer", "label", "name"]) }

            var username = stringField(obj, keys: ["username", "account", "accountName", "email", "user"])
            if username.isEmpty { username = stringField(otpDict, keys: ["account", "username", "label"]) }
            if username.isEmpty { username = stringField(loginDict, keys: ["username", "email"]) }

            var password = stringField(obj, keys: ["password"])
            if password.isEmpty { password = stringField(loginDict, keys: ["password"]) }

            var url = stringField(obj, keys: ["url", "website", "uri", "domain"])
            if url.isEmpty, let uris = loginDict["uris"] as? [[String: Any]], let firstURI = uris.first?["uri"] as? String {
                url = firstURI
            }

            let notes = stringField(obj, keys: ["notes", "note"])
            var totpDigits = (obj["digits"] as? Int) ?? (otpDict["digits"] as? Int)
            var totpPeriod = (obj["period"] as? TimeInterval) ?? (otpDict["period"] as? TimeInterval)

            var cleanedSecret = ""
            if let parsedURI = PasswordVaultEntry.parseOtpauthDetailed(secretRaw) {
                cleanedSecret = parsedURI.secret
                totpDigits = parsedURI.digits
                totpPeriod = parsedURI.period
                if title.isEmpty { title = parsedURI.title ?? "" }
                if username.isEmpty { username = parsedURI.username ?? "" }
            } else if !secretRaw.isEmpty {
                cleanedSecret = secretRaw.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
            }

            guard !cleanedSecret.isEmpty || !password.isEmpty else { continue }
            let finalTitle = title.isEmpty ? (username.isEmpty ? "Imported Account" : username) : title
            let kind: PasswordVaultItemKind = (password.isEmpty && !cleanedSecret.isEmpty) ? .totp : .login

            results.append(PasswordVaultEntry(
                title: finalTitle,
                username: username,
                password: password,
                urlString: url,
                totpSecret: cleanedSecret,
                notes: notes,
                category: PasswordVaultEntry.inferredCategory(title: finalTitle, url: url),
                itemKind: kind,
                totpDigits: totpDigits,
                totpPeriod: totpPeriod
            ))
        }
        return results
    }

    /// Auto-detects Apple Passwords CSV/TSV, Chrome/Edge/1Password/Bitwarden CSV/JSON, Microsoft Authenticator, `otpauth://`, and Wi-Fi QRs or router info blocks.
    static func detectAndParseUniversal(_ rawInput: String) -> (entries: [PasswordVaultEntry], sourceLabel: String) {
        let trimmed = rawInput
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ([], "Empty") }

        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            let jsonEntries = parseAuthenticatorJSON(trimmed)
            if !jsonEntries.isEmpty {
                let hasWiFi = jsonEntries.contains(where: { $0.itemKind == .wifi })
                return (jsonEntries, hasWiFi ? "Vault / Wi-Fi JSON" : "Authenticator / Vault JSON")
            }
        }

        let lines = trimmed
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

        if lines.allSatisfy({
            let lower = $0.lowercased()
            return lower.hasPrefix("wifi:")
                || lower.hasPrefix("otpauth-migration://")
                || lower.hasPrefix("otpauth://")
                || PasswordVaultEntry.parseStandaloneSecret($0) != nil
        }) {
            var collected: [PasswordVaultEntry] = []
            var hadMigration = false
            var hadWiFi = false
            for line in lines {
                let lower = line.lowercased()
                if lower.hasPrefix("wifi:"), let wifi = PasswordVaultEntry.parseWiFiQR(line) {
                    hadWiFi = true
                    collected.append(wifi)
                } else if lower.hasPrefix("otpauth-migration://") {
                    hadMigration = true
                    collected.append(contentsOf: PasswordVaultEntry.parseOtpauthMigration(line))
                } else if let entry = PasswordVaultEntry.parseStandaloneSecret(line) {
                    collected.append(entry)
                }
            }
            if !collected.isEmpty {
                let label: String
                if hadWiFi && collected.allSatisfy({ $0.itemKind == .wifi }) {
                    label = "Wi-Fi Network QR"
                } else if hadWiFi {
                    label = "Wi-Fi & 2FA QR Import"
                } else {
                    label = hadMigration ? "Batch 2FA Migration QR" : "2FA Setup Key / Link"
                }
                return (collected, label)
            }
        }

        let csvEntries = parseCSV(rawInput)
        if !csvEntries.isEmpty {
            let firstLower = lines.first?.lowercased() ?? ""
            let isAppleFormat = firstLower.contains("title") && firstLower.contains("otpauth")
            let isWiFiCSV = csvEntries.allSatisfy { $0.itemKind == .wifi }
            let isAllTOTP = csvEntries.allSatisfy { $0.password.isEmpty && $0.hasTOTP }
            let label = isWiFiCSV ? "Wi-Fi Networks CSV" : (isAppleFormat ? "Apple Passwords CSV" : (isAllTOTP ? "2FA CSV Export" : "Passwords CSV"))
            return (csvEntries, label)
        }

        let wifiBlockEntries = PasswordVaultEntry.parseWiFiTextBlock(rawInput)
        if !wifiBlockEntries.isEmpty {
            return (wifiBlockEntries, "Wi-Fi Info Block")
        }

        return ([], "Unrecognized Format")
    }

    static func isDuplicateCandidate(_ candidate: PasswordVaultEntry, existing: [PasswordVaultEntry]) -> Bool {
        existing.contains { item in
            guard !item.isDeleted else { return false }
            if item.itemKind == .wifi && candidate.itemKind == .wifi {
                let itemSSID = item.wifiSSID.isEmpty ? item.title : item.wifiSSID
                let candSSID = candidate.wifiSSID.isEmpty ? candidate.title : candidate.wifiSSID
                return itemSSID.caseInsensitiveCompare(candSSID) == .orderedSame
                    && item.password == candidate.password
            }
            if item.itemKind == .totp && candidate.itemKind == .totp && !candidate.totpSecret.isEmpty {
                return item.totpSecret.caseInsensitiveCompare(candidate.totpSecret) == .orderedSame
                    && item.title.caseInsensitiveCompare(candidate.title) == .orderedSame
                    && item.username.caseInsensitiveCompare(candidate.username) == .orderedSame
            }
            return item.title.caseInsensitiveCompare(candidate.title) == .orderedSame
                && item.username.caseInsensitiveCompare(candidate.username) == .orderedSame
                && item.urlString.caseInsensitiveCompare(candidate.urlString) == .orderedSame
                && item.password == candidate.password
                && item.totpSecret.caseInsensitiveCompare(candidate.totpSecret) == .orderedSame
        }
    }

    func previewImport(_ rawInput: String) -> PasswordImportPreview {
        let detected = Self.detectAndParseUniversal(rawInput)
        var duplicateCount = 0
        var loginCount = 0
        var totpCount = 0
        var wifiCount = 0
        for candidate in detected.entries {
            if Self.isDuplicateCandidate(candidate, existing: entries) {
                duplicateCount += 1
            } else {
                if candidate.itemKind == .wifi {
                    wifiCount += 1
                } else {
                    if candidate.hasTOTP { totpCount += 1 }
                    if candidate.itemKind == .login || !candidate.password.isEmpty { loginCount += 1 }
                }
            }
        }
        return PasswordImportPreview(
            entries: detected.entries,
            parsedTotal: detected.entries.count,
            loginCount: loginCount,
            totpCount: totpCount,
            wifiCount: wifiCount,
            duplicateCount: duplicateCount,
            sourceLabel: detected.sourceLabel
        )
    }

    /// Exports entries into Apple Passwords / Chrome compatible CSV format (`Title,URL,Username,Password,Notes,OTPAuth`).
    static func formatCSV(_ list: [PasswordVaultEntry]) -> String {
        func escape(_ field: String) -> String {
            let needsQuotes = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
            let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
            return needsQuotes ? "\"\(escaped)\"" : escaped
        }
        var rows = ["Title,URL,Username,Password,Notes,OTPAuth"]
        for entry in list where !entry.isDeleted {
            let otp = entry.otpauthURL?.absoluteString ?? entry.totpSecret
            let row = [
                escape(entry.title),
                escape(entry.urlString),
                escape(entry.username),
                escape(entry.password),
                escape(entry.notes),
                escape(otp)
            ].joined(separator: ",")
            rows.append(row)
        }
        return rows.joined(separator: "\n")
    }

    @discardableResult
    func importSelectedEntries(_ selected: [PasswordVaultEntry], favoriteImported: Bool = false) -> PasswordCSVImportSummary {
        guard !selected.isEmpty else {
            return PasswordCSVImportSummary(parsedTotal: 0, added: 0, skippedDuplicates: 0, withTOTPCount: 0, wifiCount: 0)
        }
        var added = 0
        var skipped = 0
        var withTOTP = 0
        var wifiAdded = 0
        for var candidate in selected {
            if Self.isDuplicateCandidate(candidate, existing: entries) {
                skipped += 1
            } else {
                if favoriteImported { candidate.isFavorite = true }
                entries.append(candidate)
                added += 1
                if candidate.hasTOTP { withTOTP += 1 }
                if candidate.itemKind == .wifi { wifiAdded += 1 }
            }
        }
        if added > 0 { saveVault() }
        return PasswordCSVImportSummary(
            parsedTotal: selected.count,
            added: added,
            skippedDuplicates: skipped,
            withTOTPCount: withTOTP,
            wifiCount: wifiAdded
        )
    }

    @discardableResult
    func importUniversalDetailed(_ rawInput: String, favoriteImported: Bool = false) -> PasswordCSVImportSummary {
        let imported = Self.detectAndParseUniversal(rawInput).entries
        return importSelectedEntries(imported, favoriteImported: favoriteImported)
    }

    @discardableResult
    func importCSVDetailed(_ rawCSV: String) -> PasswordCSVImportSummary {
        importUniversalDetailed(rawCSV)
    }

    /// Imports CSV formatted by Apple Passwords, Chrome, Edge, 1Password, or Bitwarden.
    @discardableResult
    func importCSV(_ rawCSV: String) -> Int {
        importCSVDetailed(rawCSV).added
    }

    func exportCSV() -> String {
        Self.formatCSV(activeEntries)
    }

    func exportEncryptedVault(password: String) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plain = try encoder.encode(entries)
        return try EncryptedBackupEnvelope.seal(plain, password: password)
    }

    @discardableResult
    func importEncryptedVault(data: Data, password: String) throws -> Int {
        let plain = try EncryptedBackupEnvelope.open(data, password: password)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([PasswordVaultEntry].self, from: plain)
        var added = 0
        for candidate in decoded {
            if !entries.contains(where: { $0.id == candidate.id }) {
                entries.append(candidate)
                added += 1
            }
        }
        if added > 0 { saveVault() }
        return added
    }

    private func saveVault() {
        guard isUnlocked else { return }
        do {
            let key = try loadOrCreateMasterKey()
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let plain = try encoder.encode(entries)
            guard let combined = try AES.GCM.seal(plain, using: key).combined else { return }
            PrivateKeychain.write(combined, vaultKeychainAccount(for: activeProfileId))
            let audit = PasswordHealthSummary.analyze(entries)
            BudgetSharedBridge.setVaultMetrics(count: audit.totalCount, healthScore: audit.overallScore)
        } catch {
            lastError = "Failed to save encrypted vault."
        }
    }

    private func loadOrCreateMasterKey() throws -> SymmetricKey {
        if let existing = PrivateKeychain.read(keyAccount), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let fresh = SymmetricKey(size: .bits256)
        let raw = fresh.withUnsafeBytes { Data($0) }
        PrivateKeychain.write(raw, keyAccount)
        return fresh
    }

    private static func splitCSVRowsStatic(_ input: String) -> [String] {
        var rows: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\"" {
                if inQuotes, i + 1 < chars.count, chars[i + 1] == "\"" {
                    current.append("\"\"")
                    i += 1
                } else {
                    inQuotes.toggle()
                    current.append(ch)
                }
            } else if ch == "\n" && !inQuotes {
                if !current.trimmingCharacters(in: .whitespaces).isEmpty {
                    rows.append(current)
                }
                current = ""
            } else {
                current.append(ch)
            }
            i += 1
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty {
            rows.append(current)
        }
        return rows
    }

    private static func parseCSVLineStatic(_ line: String, delimiter: Character = ",") -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let char = chars[i]
            if char == "\"" {
                if inQuotes, i + 1 < chars.count, chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 1
                } else {
                    inQuotes.toggle()
                }
            } else if char == delimiter && !inQuotes {
                result.append(current)
                current = ""
            } else {
                current.append(char)
            }
            i += 1
        }
        result.append(current)
        return result
    }
}
// MARK: - Opt-In HIBP k-Anonymity Breach Checker

nonisolated enum HIBPBreachChecker {
    static func sha1Hex(_ input: String) -> String {
        let digest = Insecure.SHA1.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    static func parseRangeResponse(_ responseText: String, fullSHA1Hex: String) -> Int {
        guard fullSHA1Hex.count > 5 else { return 0 }
        let suffix = String(fullSHA1Hex.dropFirst(5)).uppercased()
        for rawLine in responseText.split(whereSeparator: \.isNewline) {
            let parts = rawLine.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let candidate = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if candidate == suffix {
                return Int(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            }
        }
        return 0
    }

    static func fetchRange(prefix: String, session: URLSession = .shared) async -> String? {
        let clean = String(prefix.uppercased().prefix(5))
        guard clean.count == 5, let url = URL(string: "https://api.pwnedpasswords.com/range/\(clean)") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.setValue("true", forHTTPHeaderField: "Add-Padding")
        request.setValue("BUDgetApp-iOS/3.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let body = String(data: data, encoding: .utf8) else {
            return nil
        }
        return body
    }
}

