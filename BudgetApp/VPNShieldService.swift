import Foundation
import Combine
import SwiftUI
#if canImport(NetworkExtension)
import NetworkExtension
#endif

// MARK: - VPN & Encrypted DNS Models

nonisolated enum VPNViewExperience: String, Codable, CaseIterable, Identifiable, Sendable {
    case simple = "Quick Shield"
    case nerd = "Nerd Lab"
    var id: String { rawValue }
}

nonisolated enum VPNProtectionPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case bankingPublicWiFi = "Banking & Public Wi-Fi"
    case blockAdsTrackers = "Block Ads & Trackers"
    case maximumPrivacy = "Maximum Privacy"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .bankingPublicWiFi: return "building.columns.fill"
        case .blockAdsTrackers: return "hand.raised.slash.fill"
        case .maximumPrivacy: return "lock.shield.fill"
        }
    }

    var summary: String {
        switch self {
        case .bankingPublicWiFi: return "Stops phishing & malware on café/airport Wi-Fi."
        case .blockAdsTrackers: return "Cuts trackers, analytics & intrusive ads system-wide."
        case .maximumPrivacy: return "Swiss no-log DNS + strict IPv6 & non-VPN leak lock."
        }
    }

    var colorHex: String {
        switch self {
        case .bankingPublicWiFi: return "10B981"
        case .blockAdsTrackers: return "3B82F6"
        case .maximumPrivacy: return "A855F7"
        }
    }
}

nonisolated enum DNSShieldProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case cloudflareMalware = "Cloudflare Malware Block"
    case cloudflareFamily = "Cloudflare Safe Family"
    case quad9 = "Quad9 Threat Intelligence"
    case adguard = "AdGuard Ad & Tracker Block"
    case custom = "Custom DoH Server"

    var id: String { rawValue }

    var dohURLString: String {
        switch self {
        case .cloudflareMalware: return "https://security.cloudflare-dns.com/dns-query"
        case .cloudflareFamily: return "https://family.cloudflare-dns.com/dns-query"
        case .quad9: return "https://dns.quad9.net/dns-query"
        case .adguard: return "https://dns.adguard-dns.com/dns-query"
        case .custom: return "https://dns.nextdns.io/"
        }
    }

    var dotHost: String {
        switch self {
        case .cloudflareMalware: return "security.cloudflare-dns.com"
        case .cloudflareFamily: return "family.cloudflare-dns.com"
        case .quad9: return "dns.quad9.net"
        case .adguard: return "dns.adguard-dns.com"
        case .custom: return "dns.nextdns.io"
        }
    }

    var primaryIPs: [String] {
        switch self {
        case .cloudflareMalware: return ["1.1.1.2", "1.0.0.2"]
        case .cloudflareFamily: return ["1.1.1.3", "1.0.0.3"]
        case .quad9: return ["9.9.9.9", "149.112.112.112"]
        case .adguard: return ["94.140.14.14", "94.140.15.15"]
        case .custom: return ["1.1.1.2"]
        }
    }

    var tagline: String {
        switch self {
        case .cloudflareMalware: return "Blocks bank phishing & malware domains via DNS-over-HTTPS."
        case .cloudflareFamily: return "Blocks malware, phishing, and adult domains system-wide."
        case .quad9: return "Swiss-backed threat intelligence filtering (no IP logging)."
        case .adguard: return "Stops trackers, telemetry, and mobile ad networks."
        case .custom: return "Specify your own NextDNS or private DoH endpoint."
        }
    }
}

nonisolated enum DNSTransportKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case doh = "DNS-over-HTTPS (DoH · 443)"
    case dot = "DNS-over-TLS (DoT · 853)"
    var id: String { rawValue }
}

nonisolated enum VPNServerRegion: String, Codable, CaseIterable, Identifiable, Sendable {
    case toronto = "Canada · Toronto"
    case vancouver = "Canada · Vancouver"
    case newYork = "USA · New York"
    case sanJose = "USA · San Jose"
    case london = "UK · London"
    case zurich = "Switzerland · Zurich"
    case dubai = "UAE · Dubai"
    case singapore = "Singapore"

    var id: String { rawValue }

    var flag: String {
        switch self {
        case .toronto, .vancouver: return "🇨🇦"
        case .newYork, .sanJose: return "🇺🇸"
        case .london: return "🇬🇧"
        case .zurich: return "🇨🇭"
        case .dubai: return "🇦🇪"
        case .singapore: return "🇸🇬"
        }
    }

    var shortName: String {
        switch self {
        case .toronto: return "Toronto"
        case .vancouver: return "Vancouver"
        case .newYork: return "New York"
        case .sanJose: return "San Jose"
        case .london: return "London"
        case .zurich: return "Zurich"
        case .dubai: return "Dubai"
        case .singapore: return "Singapore"
        }
    }

    var defaultHost: String {
        switch self {
        case .toronto: return "ca-yyz.vpn.budget.local"
        case .vancouver: return "ca-yvr.vpn.budget.local"
        case .newYork: return "us-nyc.vpn.budget.local"
        case .sanJose: return "us-sjc.vpn.budget.local"
        case .london: return "uk-lon.vpn.budget.local"
        case .zurich: return "ch-zrh.vpn.budget.local"
        case .dubai: return "ae-dxb.vpn.budget.local"
        case .singapore: return "sg-sin.vpn.budget.local"
        }
    }
}

nonisolated enum VPNProtocolKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case ikev2 = "IKEv2 / IPsec"
    case wireguardProfile = "WireGuard / Custom Profile"
    case dnsOnly = "Encrypted DNS Only (No Tunnel)"

    var id: String { rawValue }
}

nonisolated enum VPNCipherSuite: String, Codable, CaseIterable, Identifiable, Sendable {
    case aes256GcmSha256 = "AES-256-GCM + SHA-256 (ECP-256)"
    case chacha20Poly1305 = "ChaCha20-Poly1305 (Curve25519)"
    case aes256Sha384 = "AES-256 + SHA-384 (ECP-384)"

    var id: String { rawValue }
}

nonisolated enum VPNOnDemandPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case untrustedWiFi = "Untrusted Wi-Fi Only"
    case wifiAndCellular = "All Wi-Fi & Cellular"
    case manual = "Manual Toggle Only"

    var id: String { rawValue }
}

nonisolated enum VPNTunnelState: String, Sendable {
    case disconnected = "Off"
    case connecting = "Connecting..."
    case connected = "Protected"
    case reasserting = "Reconnecting..."
    case disconnecting = "Disconnecting..."
    case entitlementRequired = "Developer Capability Required"
}

// MARK: - VPN & Encrypted DNS Manager

@MainActor
final class VPNShieldManager: ObservableObject {
    static let shared = VPNShieldManager()

    private let prefsKey = "h2_vpn_shield_prefs_v2"
    private let legacyPrefsKey = "h2_vpn_shield_prefs_v1"

    struct Config: Codable, Equatable, Sendable {
        var experience: VPNViewExperience = .simple
        var preset: VPNProtectionPreset = .bankingPublicWiFi
        var dnsEnabled: Bool = false
        var dnsProvider: DNSShieldProvider = .cloudflareMalware
        var dnsTransport: DNSTransportKind = .doh
        var customDOHURL: String = "https://security.cloudflare-dns.com/dns-query"
        var customBootstrapIP: String = "1.1.1.2"
        var vpnRegion: VPNServerRegion = .toronto
        var vpnProtocol: VPNProtocolKind = .ikev2
        var cipherSuite: VPNCipherSuite = .aes256GcmSha256
        var mtu: Int = 1420
        var customServerHost: String = ""
        var customRemoteIdentifier: String = ""
        var vpnUsername: String = ""
        var killSwitchEnabled: Bool = true
        var ipv6LeakGuard: Bool = true
        var onDemandPolicy: VPNOnDemandPolicy = .untrustedWiFi
        var trustedSSIDs: String = ""
        var splitTunnelExclusions: String = "10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16"
        var wireguardPublicKey: String = ""
        var excludeLocalLAN: Bool = true

        var parsedSplitTunnelCIDRs: [String] {
            splitTunnelExclusions
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
    }

    @Published var config: Config = Config() {
        didSet { savePrefs() }
    }
    @Published private(set) var tunnelState: VPNTunnelState = .disconnected
    @Published private(set) var dnsProfileActive = false
    @Published private(set) var connectedSince: Date?
    @Published private(set) var statusMessage: String?
    @Published private(set) var lastLatencyMs: Int?
    @Published private(set) var isProbingLatency = false
    @Published private(set) var requiresPaidEntitlementNotice = false

    private var observer: NSObjectProtocol?

    private init() {
        loadPrefs()
        refreshSystemState()
    }

    private func loadPrefs() {
        if let data = UserDefaults.standard.data(forKey: prefsKey),
           let decoded = try? JSONDecoder().decode(Config.self, from: data) {
            config = decoded
            return
        }
        if let data = UserDefaults.standard.data(forKey: legacyPrefsKey),
           let legacy = try? JSONDecoder().decode(LegacyConfig.self, from: data) {
            config.dnsEnabled = legacy.dnsEnabled
            config.dnsProvider = legacy.dnsProvider
            config.customDOHURL = legacy.customDOHURL
            config.vpnRegion = legacy.vpnRegion
            config.customServerHost = legacy.customServerHost
            config.customRemoteIdentifier = legacy.customRemoteIdentifier
            config.vpnUsername = legacy.vpnUsername
            config.killSwitchEnabled = legacy.killSwitchEnabled
            config.excludeLocalLAN = legacy.excludeLocalLAN
        }
    }

    private struct LegacyConfig: Codable {
        var dnsEnabled: Bool
        var dnsProvider: DNSShieldProvider
        var customDOHURL: String
        var vpnRegion: VPNServerRegion
        var customServerHost: String
        var customRemoteIdentifier: String
        var vpnUsername: String
        var killSwitchEnabled: Bool
        var excludeLocalLAN: Bool
    }

    private func savePrefs() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: prefsKey)
        }
    }

    func applyPreset(_ preset: VPNProtectionPreset) {
        config.preset = preset
        switch preset {
        case .bankingPublicWiFi:
            config.dnsProvider = .cloudflareMalware
            config.killSwitchEnabled = true
            config.onDemandPolicy = .untrustedWiFi
            config.ipv6LeakGuard = true
            config.mtu = 1420
        case .blockAdsTrackers:
            config.dnsProvider = .adguard
            config.killSwitchEnabled = false
            config.onDemandPolicy = .wifiAndCellular
            config.ipv6LeakGuard = true
            config.mtu = 1420
        case .maximumPrivacy:
            config.dnsProvider = .quad9
            config.killSwitchEnabled = true
            config.onDemandPolicy = .wifiAndCellular
            config.ipv6LeakGuard = true
            config.cipherSuite = .chacha20Poly1305
            config.mtu = 1280
        }
    }

    /// One-tap shield toggle for Simple Mode: enables Encrypted DNS (and VPN tunnel if host is configured).
    func toggleQuickShield() async {
        let currentlyOn = dnsProfileActive || tunnelState == .connected
        if currentlyOn {
            await applyEncryptedDNSSettings(enable: false)
            if tunnelState == .connected || tunnelState == .connecting {
                disconnectVPN()
            }
        } else {
            await applyEncryptedDNSSettings(enable: true)
            let host = config.customServerHost.trimmingCharacters(in: .whitespacesAndNewlines)
            if !host.isEmpty && config.vpnProtocol == .ikev2 {
                await connectVPN()
            }
        }
    }

    func generatedConfigPreview() -> String {
        let cidrs = config.parsedSplitTunnelCIDRs.joined(separator: ", ")
        let host = config.customServerHost.isEmpty ? config.vpnRegion.defaultHost : config.customServerHost
        if config.vpnProtocol == .wireguardProfile {
            return """
            # BUDget WireGuard Profile (\(config.vpnRegion.rawValue))
            [Interface]
            PrivateKey = <stored-in-keychain>
            DNS = \(config.dnsProvider.primaryIPs.joined(separator: ", "))
            MTU = \(config.mtu)

            [Peer]
            PublicKey = \(config.wireguardPublicKey.isEmpty ? "<peer-curve25519-key>" : config.wireguardPublicKey)
            Endpoint = \(host):51820
            AllowedIPs = \(config.killSwitchEnabled ? "0.0.0.0/0" : "0.0.0.0/1, 128.0.0.0/1")
            # Excluded Split-Tunnel CIDRs: \(cidrs.isEmpty ? "none" : cidrs)
            """
        }
        return """
        # BUDget IKEv2 / Encrypted DNS Profile
        Mode: \(config.vpnProtocol.rawValue)
        Region: \(config.vpnRegion.flag) \(config.vpnRegion.rawValue)
        Endpoint: \(host)
        Cipher: \(config.cipherSuite.rawValue)
        MTU: \(config.mtu) bytes | IPv6 Leak Guard: \(config.ipv6LeakGuard ? "ON" : "OFF")
        DNS: \(config.dnsTransport == .doh ? config.dnsProvider.dohURLString : config.dnsProvider.dotHost) (Bootstrap: \(config.customBootstrapIP))
        On-Demand: \(config.onDemandPolicy.rawValue)
        Split-Tunnel Exclude: \(cidrs.isEmpty ? "none" : cidrs)
        """
    }

    func probeDNSLatency() async {
        guard !isProbingLatency else { return }
        isProbingLatency = true
        defer { isProbingLatency = false }
        let targetString = config.dnsProvider == .custom ? config.customDOHURL : config.dnsProvider.dohURLString
        guard let url = URL(string: targetString) else {
            lastLatencyMs = nil
            statusMessage = "Invalid DoH endpoint URL."
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        request.httpMethod = "HEAD"
        let start = Date()
        do {
            _ = try await URLSession.shared.data(for: request)
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            lastLatencyMs = ms
            statusMessage = "Endpoint reachable in \(ms) ms (\(url.host ?? "DNS"))."
        } catch {
            lastLatencyMs = nil
            statusMessage = "Probe failed: \(error.localizedDescription)"
        }
    }

    func refreshSystemState() {
        #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
        NEDNSSettingsManager.shared().loadFromPreferences { [weak self] error in
            guard let strongSelf = self else { return }
            Task { @MainActor in
                if let error {
                    strongSelf.handleNEError(error, context: "Encrypted DNS")
                    strongSelf.dnsProfileActive = false
                } else {
                    strongSelf.dnsProfileActive = NEDNSSettingsManager.shared().isEnabled
                }
            }
        }

        NEVPNManager.shared().loadFromPreferences { [weak self] error in
            guard let strongSelf = self else { return }
            Task { @MainActor in
                if let error {
                    strongSelf.handleNEError(error, context: "VPN Tunnel")
                } else {
                    strongSelf.syncTunnelState(from: NEVPNManager.shared().connection.status)
                }
            }
        }

        if observer == nil {
            observer = NotificationCenter.default.addObserver(
                forName: .NEVPNStatusDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let strongSelf = self else { return }
                Task { @MainActor in
                    strongSelf.syncTunnelState(from: NEVPNManager.shared().connection.status)
                }
            }
        }
        #endif
    }

    func applyEncryptedDNSSettings(enable: Bool) async {
        config.dnsEnabled = enable
        #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
        let manager = NEDNSSettingsManager.shared()
        do {
            try await manager.loadFromPreferences()
            if !enable {
                try await manager.removeFromPreferences()
                dnsProfileActive = false
                BudgetSharedBridge.setVPNShieldActive(tunnelState == .connected)
                statusMessage = "System Encrypted DNS profile removed."
                requiresPaidEntitlementNotice = false
                return
            }

            let bootstrap = config.customBootstrapIP.trimmingCharacters(in: .whitespacesAndNewlines)
            let servers = bootstrap.isEmpty ? config.dnsProvider.primaryIPs : [bootstrap]
            if config.dnsTransport == .dot {
                let dot = NEDNSOverTLSSettings(servers: servers)
                dot.serverName = config.dnsProvider.dotHost
                manager.dnsSettings = dot
            } else {
                let targetURLString = config.dnsProvider == .custom ? config.customDOHURL : config.dnsProvider.dohURLString
                guard let url = URL(string: targetURLString) else {
                    statusMessage = "Invalid DNS-over-HTTPS URL."
                    return
                }
                let doh = NEDNSOverHTTPSSettings(servers: servers)
                doh.serverURL = url
                manager.dnsSettings = doh
            }
            manager.localizedDescription = "BUDget Encrypted DNS (\(config.dnsProvider.rawValue))"
            try await manager.saveToPreferences()
            dnsProfileActive = true
            BudgetSharedBridge.setVPNShieldActive(true)
            requiresPaidEntitlementNotice = false
            statusMessage = "Encrypted DNS active via \(config.dnsProvider.rawValue). Check iOS Settings → General → VPN & Device Management → DNS."
        } catch {
            handleNEError(error, context: "Encrypted DNS")
        }
        #else
        statusMessage = "NetworkExtension DNS settings are unavailable on this platform."
        #endif
    }

    func connectVPN(sharedSecret: String = "", password: String = "") async {
        if config.vpnProtocol == .dnsOnly {
            await applyEncryptedDNSSettings(enable: true)
            return
        }
        if config.vpnProtocol == .wireguardProfile {
            statusMessage = "WireGuard profile saved locally (\(config.mtu) MTU, \(config.parsedSplitTunnelCIDRs.count) split-tunnel CIDRs). Copy profile config from Nerd Lab to import."
            return
        }
        #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
        let host = config.customServerHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else {
            statusMessage = "Enter a valid VPN IKEv2 server hostname (e.g. vpn.yourdomain.com) before connecting."
            return
        }

        let manager = NEVPNManager.shared()
        do {
            try await manager.loadFromPreferences()
            let ike = NEVPNProtocolIKEv2()
            ike.serverAddress = host
            ike.remoteIdentifier = config.customRemoteIdentifier.isEmpty ? host : config.customRemoteIdentifier
            ike.username = config.vpnUsername.isEmpty ? "budget-user" : config.vpnUsername
            ike.authenticationMethod = sharedSecret.isEmpty ? .none : .sharedSecret
            ike.useExtendedAuthentication = !password.isEmpty
            ike.deadPeerDetectionRate = .medium
            ike.includeAllNetworks = config.killSwitchEnabled
            ike.excludeLocalNetworks = config.excludeLocalLAN
            ike.mtu = min(1500, max(1280, config.mtu))

            switch config.cipherSuite {
            case .aes256GcmSha256:
                ike.ikeSecurityAssociationParameters.encryptionAlgorithm = .algorithmAES256GCM
                ike.ikeSecurityAssociationParameters.integrityAlgorithm = .SHA256
                ike.ikeSecurityAssociationParameters.diffieHellmanGroup = .group19
                ike.childSecurityAssociationParameters.encryptionAlgorithm = .algorithmAES256GCM
                ike.childSecurityAssociationParameters.integrityAlgorithm = .SHA256
            case .chacha20Poly1305:
                ike.ikeSecurityAssociationParameters.encryptionAlgorithm = .algorithmChaCha20Poly1305
                ike.ikeSecurityAssociationParameters.integrityAlgorithm = .SHA256
                ike.ikeSecurityAssociationParameters.diffieHellmanGroup = .group31
                ike.childSecurityAssociationParameters.encryptionAlgorithm = .algorithmChaCha20Poly1305
                ike.childSecurityAssociationParameters.integrityAlgorithm = .SHA256
            case .aes256Sha384:
                ike.ikeSecurityAssociationParameters.encryptionAlgorithm = .algorithmAES256
                ike.ikeSecurityAssociationParameters.integrityAlgorithm = .SHA384
                ike.ikeSecurityAssociationParameters.diffieHellmanGroup = .group20
                ike.childSecurityAssociationParameters.encryptionAlgorithm = .algorithmAES256
                ike.childSecurityAssociationParameters.integrityAlgorithm = .SHA384
            }

            if !sharedSecret.isEmpty {
                let secretData = Data(sharedSecret.utf8)
                PrivateKeychain.write(secretData, "h2-vpn-shared-secret")
                ike.sharedSecretReference = keychainPersistentRef(account: "h2-vpn-shared-secret")
            }
            if !password.isEmpty {
                let pwData = Data(password.utf8)
                PrivateKeychain.write(pwData, "h2-vpn-password")
                ike.passwordReference = keychainPersistentRef(account: "h2-vpn-password")
            }

            manager.protocolConfiguration = ike
            manager.localizedDescription = "BUDget Shield (\(config.vpnRegion.rawValue))"
            manager.isEnabled = true

            var rules: [NEOnDemandRule] = []
            let trusted = config.trustedSSIDs
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !trusted.isEmpty {
                let ignoreTrusted = NEOnDemandRuleDisconnect()
                ignoreTrusted.ssidMatch = trusted
                rules.append(ignoreTrusted)
            }
            switch config.onDemandPolicy {
            case .untrustedWiFi:
                manager.isOnDemandEnabled = true
                let wifiRule = NEOnDemandRuleConnect()
                wifiRule.interfaceTypeMatch = .wiFi
                rules.append(wifiRule)
            case .wifiAndCellular:
                manager.isOnDemandEnabled = true
                rules.append(NEOnDemandRuleConnect())
            case .manual:
                manager.isOnDemandEnabled = false
                rules = []
            }
            manager.onDemandRules = rules

            try await manager.saveToPreferences()
            try manager.connection.startVPNTunnel()
            requiresPaidEntitlementNotice = false
            statusMessage = "Connecting IKEv2 tunnel to \(host)..."
        } catch {
            handleNEError(error, context: "Personal VPN")
        }
        #else
        statusMessage = "VPN tunnel is unavailable on this platform."
        #endif
    }

    func disconnectVPN() {
        #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
        NEVPNManager.shared().connection.stopVPNTunnel()
        connectedSince = nil
        statusMessage = "VPN disconnected."
        #endif
    }

    #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
    private func syncTunnelState(from status: NEVPNStatus) {
        switch status {
        case .connected:
            tunnelState = .connected
            if connectedSince == nil { connectedSince = Date() }
        case .connecting:
            tunnelState = .connecting
        case .reasserting:
            tunnelState = .reasserting
        case .disconnecting:
            tunnelState = .disconnecting
        case .invalid, .disconnected:
            tunnelState = .disconnected
            connectedSince = nil
        @unknown default:
            tunnelState = .disconnected
        }
        BudgetSharedBridge.setVPNShieldActive(dnsProfileActive || tunnelState == .connected)
    }

    private func handleNEError(_ error: Error, context: String) {
        let nsError = error as NSError
        let msg = nsError.localizedDescription
        if nsError.domain == NEVPNErrorDomain || msg.localizedCaseInsensitiveContains("entitlement") || msg.localizedCaseInsensitiveContains("permission") || nsError.code == 1 || nsError.code == 5 {
            requiresPaidEntitlementNotice = true
            tunnelState = .entitlementRequired
            statusMessage = "\(context) configuration saved locally. OS-level activation requires a paid Apple Developer provisioning profile with the Network Extensions / Personal VPN capability enabled."
        } else {
            statusMessage = "\(context): \(msg)"
        }
    }

    private func keychainPersistentRef(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "ca.sheridancollege.BudgetApp.private",
            kSecAttrAccount as String: account,
            kSecReturnPersistentRef as String: true
        ]
        var ref: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &ref) == errSecSuccess ? ref as? Data : nil
    }
    #endif
}
