import Foundation
import Combine
import SwiftUI
#if canImport(NetworkExtension)
import NetworkExtension
#endif

// MARK: - VPN & Encrypted DNS Models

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
    case ipsec = "IPsec (EAP)"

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

    private let prefsKey = "h2_vpn_shield_prefs_v1"

    struct Config: Codable, Equatable {
        var dnsEnabled: Bool = false
        var dnsProvider: DNSShieldProvider = .cloudflareMalware
        var customDOHURL: String = "https://security.cloudflare-dns.com/dns-query"
        var vpnRegion: VPNServerRegion = .toronto
        var vpnProtocol: VPNProtocolKind = .ikev2
        var customServerHost: String = ""
        var customRemoteIdentifier: String = ""
        var vpnUsername: String = ""
        var killSwitchEnabled: Bool = true
        var onDemandUntrustedWiFi: Bool = true
        var excludeLocalLAN: Bool = true
    }

    @Published var config: Config = Config() {
        didSet { savePrefs() }
    }
    @Published private(set) var tunnelState: VPNTunnelState = .disconnected
    @Published private(set) var dnsProfileActive = false
    @Published private(set) var connectedSince: Date?
    @Published private(set) var statusMessage: String?
    @Published private(set) var requiresPaidEntitlementNotice = false

    private var observer: NSObjectProtocol?

    private init() {
        loadPrefs()
        refreshSystemState()
    }

    private func loadPrefs() {
        guard let data = UserDefaults.standard.data(forKey: prefsKey),
              let decoded = try? JSONDecoder().decode(Config.self, from: data) else { return }
        config = decoded
    }

    private func savePrefs() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: prefsKey)
        }
    }

    func refreshSystemState() {
        #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
        NEDNSSettingsManager.shared().loadFromPreferences { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.handleNEError(error, context: "Encrypted DNS")
                    self.dnsProfileActive = false
                } else {
                    self.dnsProfileActive = NEDNSSettingsManager.shared().isEnabled
                }
            }
        }

        NEVPNManager.shared().loadFromPreferences { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.handleNEError(error, context: "VPN Tunnel")
                } else {
                    self.syncTunnelState(from: NEVPNManager.shared().connection.status)
                }
            }
        }

        if observer == nil {
            observer = NotificationCenter.default.addObserver(
                forName: .NEVPNStatusDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.syncTunnelState(from: NEVPNManager.shared().connection.status)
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

            let targetURLString = config.dnsProvider == .custom ? config.customDOHURL : config.dnsProvider.dohURLString
            guard let url = URL(string: targetURLString) else {
                statusMessage = "Invalid DNS-over-HTTPS URL."
                return
            }
            let doh = NEDNSOverHTTPSSettings(servers: config.dnsProvider.primaryIPs)
            doh.serverURL = url
            manager.localizedDescription = "BUDget Encrypted DNS (\(config.dnsProvider.rawValue))"
            manager.dnsSettings = doh
            try await manager.saveToPreferences()
            dnsProfileActive = true
            BudgetSharedBridge.setVPNShieldActive(true)
            requiresPaidEntitlementNotice = false
            statusMessage = "Encrypted DNS active via \(config.dnsProvider.rawValue). Go to iOS Settings → General → VPN & Device Management → DNS to verify."
        } catch {
            handleNEError(error, context: "Encrypted DNS")
        }
        #else
        statusMessage = "NetworkExtension DNS settings are unavailable on this platform."
        #endif
    }

    func connectVPN(sharedSecret: String = "", password: String = "") async {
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
            manager.localizedDescription = "BUDget Banking Shield (\(config.vpnRegion.rawValue))"
            manager.isEnabled = true
            manager.isOnDemandEnabled = config.onDemandUntrustedWiFi
            if config.onDemandUntrustedWiFi {
                let wifiRule = NEOnDemandRuleConnect()
                wifiRule.interfaceTypeMatch = .wiFi
                manager.onDemandRules = [wifiRule]
            } else {
                manager.onDemandRules = []
            }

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
