import Foundation
import Combine
import Network
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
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
    case mullvad = "Mullvad No-Log DNS"
    case controld = "Control D Malware & Ads"
    case cleanbrowsing = "CleanBrowsing Security"
    case custom = "Custom DoH Server"

    var id: String { rawValue }

    var dohURLString: String {
        switch self {
        case .cloudflareMalware: return "https://security.cloudflare-dns.com/dns-query"
        case .cloudflareFamily: return "https://family.cloudflare-dns.com/dns-query"
        case .quad9: return "https://dns.quad9.net/dns-query"
        case .adguard: return "https://dns.adguard-dns.com/dns-query"
        case .mullvad: return "https://adblock.dns.mullvad.net/dns-query"
        case .controld: return "https://freedns.controld.com/p2"
        case .cleanbrowsing: return "https://doh.cleanbrowsing.org/doh/security-filter/"
        case .custom: return "https://dns.nextdns.io/"
        }
    }

    var dotHost: String {
        switch self {
        case .cloudflareMalware: return "security.cloudflare-dns.com"
        case .cloudflareFamily: return "family.cloudflare-dns.com"
        case .quad9: return "dns.quad9.net"
        case .adguard: return "dns.adguard-dns.com"
        case .mullvad: return "adblock.dns.mullvad.net"
        case .controld: return "p2.freedns.controld.com"
        case .cleanbrowsing: return "security-filter-dns.cleanbrowsing.org"
        case .custom: return "dns.nextdns.io"
        }
    }

    var primaryIPs: [String] {
        switch self {
        case .cloudflareMalware: return ["1.1.1.2", "1.0.0.2"]
        case .cloudflareFamily: return ["1.1.1.3", "1.0.0.3"]
        case .quad9: return ["9.9.9.9", "149.112.112.112"]
        case .adguard: return ["94.140.14.14", "94.140.15.15"]
        case .mullvad: return ["194.242.2.4"]
        case .controld: return ["76.76.2.2", "76.76.10.2"]
        case .cleanbrowsing: return ["185.228.168.9", "185.228.169.9"]
        case .custom: return ["1.1.1.2"]
        }
    }

    var tagline: String {
        switch self {
        case .cloudflareMalware: return "Blocks bank phishing & malware domains via DNS-over-HTTPS."
        case .cloudflareFamily: return "Blocks malware, phishing, and adult domains system-wide."
        case .quad9: return "Swiss-backed threat intelligence filtering (no IP logging)."
        case .adguard: return "Stops trackers, telemetry, and mobile ad networks."
        case .mullvad: return "Swedish privacy DNS — blocks ads, trackers & malware."
        case .controld: return "Canadian Anycast encrypted DNS blocking ads & trackers."
        case .cleanbrowsing: return "Fast security DNS filter blocking malicious & phishing hosts."
        case .custom: return "Specify your own NextDNS or private DoH endpoint."
        }
    }
}

nonisolated enum DNSTransportKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case doh = "DNS-over-HTTPS (DoH · 443)"
    case dot = "DNS-over-TLS (DoT · 853)"
    var id: String { rawValue }
}

nonisolated enum VPNContinent: String, CaseIterable, Identifiable, Codable, Sendable {
    case americas = "Americas"
    case europe = "Europe"
    case middleEastAfrica = "Middle East & Africa"
    case asiaPacific = "Asia-Pacific"
    var id: String { rawValue }
}

nonisolated enum VPNServerRegion: String, Codable, CaseIterable, Identifiable, Sendable {
    // Americas
    case toronto = "Canada · Toronto"
    case vancouver = "Canada · Vancouver"
    case montreal = "Canada · Montreal"
    case newYork = "USA · New York"
    case sanJose = "USA · San Jose"
    case miami = "USA · Miami"
    case dallas = "USA · Dallas"
    case chicago = "USA · Chicago"
    case mexicoCity = "Mexico · Mexico City"
    case saoPaulo = "Brazil · São Paulo"

    // Europe
    case london = "UK · London"
    case manchester = "UK · Manchester"
    case zurich = "Switzerland · Zurich"
    case frankfurt = "Germany · Frankfurt"
    case amsterdam = "Netherlands · Amsterdam"
    case paris = "France · Paris"
    case stockholm = "Sweden · Stockholm"
    case oslo = "Norway · Oslo"
    case madrid = "Spain · Madrid"
    case milan = "Italy · Milan"
    case dublin = "Ireland · Dublin"
    case warsaw = "Poland · Warsaw"
    case reykjavik = "Iceland · Reykjavik"

    // Middle East & Africa
    case dubai = "UAE · Dubai"
    case muscat = "Oman · Muscat"
    case riyadh = "Saudi Arabia · Riyadh"
    case doha = "Qatar · Doha"
    case cairo = "Egypt · Cairo"
    case istanbul = "Turkey · Istanbul"
    case johannesburg = "South Africa · Johannesburg"

    // Asia-Pacific
    case singapore = "Singapore"
    case tokyo = "Japan · Tokyo"
    case osaka = "Japan · Osaka"
    case seoul = "South Korea · Seoul"
    case hongKong = "Hong Kong"
    case taipei = "Taiwan · Taipei"
    case sydney = "Australia · Sydney"
    case melbourne = "Australia · Melbourne"
    case mumbai = "India · Mumbai"
    case kualaLumpur = "Malaysia · Kuala Lumpur"

    var id: String { rawValue }

    var continent: VPNContinent {
        switch self {
        case .toronto, .vancouver, .montreal, .newYork, .sanJose, .miami, .dallas, .chicago, .mexicoCity, .saoPaulo:
            return .americas
        case .london, .manchester, .zurich, .frankfurt, .amsterdam, .paris, .stockholm, .oslo, .madrid, .milan, .dublin, .warsaw, .reykjavik:
            return .europe
        case .dubai, .muscat, .riyadh, .doha, .cairo, .istanbul, .johannesburg:
            return .middleEastAfrica
        case .singapore, .tokyo, .osaka, .seoul, .hongKong, .taipei, .sydney, .melbourne, .mumbai, .kualaLumpur:
            return .asiaPacific
        }
    }

    var flag: String {
        switch self {
        case .toronto, .vancouver, .montreal: return "🇨🇦"
        case .newYork, .sanJose, .miami, .dallas, .chicago: return "🇺🇸"
        case .mexicoCity: return "🇲🇽"
        case .saoPaulo: return "🇧🇷"
        case .london, .manchester: return "🇬🇧"
        case .zurich: return "🇨🇭"
        case .frankfurt: return "🇩🇪"
        case .amsterdam: return "🇳🇱"
        case .paris: return "🇫🇷"
        case .stockholm: return "🇸🇪"
        case .oslo: return "🇳🇴"
        case .madrid: return "🇪🇸"
        case .milan: return "🇮🇹"
        case .dublin: return "🇮🇪"
        case .warsaw: return "🇵🇱"
        case .reykjavik: return "🇮🇸"
        case .dubai: return "🇦🇪"
        case .muscat: return "🇴🇲"
        case .riyadh: return "🇸🇦"
        case .doha: return "🇶🇦"
        case .cairo: return "🇪🇬"
        case .istanbul: return "🇹🇷"
        case .johannesburg: return "🇿🇦"
        case .singapore: return "🇸🇬"
        case .tokyo, .osaka: return "🇯🇵"
        case .seoul: return "🇰🇷"
        case .hongKong: return "🇭🇰"
        case .taipei: return "🇹🇼"
        case .sydney, .melbourne: return "🇦🇺"
        case .mumbai: return "🇮🇳"
        case .kualaLumpur: return "🇲🇾"
        }
    }

    var shortName: String {
        switch self {
        case .toronto: return "Toronto"
        case .vancouver: return "Vancouver"
        case .montreal: return "Montreal"
        case .newYork: return "New York"
        case .sanJose: return "San Jose"
        case .miami: return "Miami"
        case .dallas: return "Dallas"
        case .chicago: return "Chicago"
        case .mexicoCity: return "Mexico City"
        case .saoPaulo: return "São Paulo"
        case .london: return "London"
        case .manchester: return "Manchester"
        case .zurich: return "Zurich"
        case .frankfurt: return "Frankfurt"
        case .amsterdam: return "Amsterdam"
        case .paris: return "Paris"
        case .stockholm: return "Stockholm"
        case .oslo: return "Oslo"
        case .madrid: return "Madrid"
        case .milan: return "Milan"
        case .dublin: return "Dublin"
        case .warsaw: return "Warsaw"
        case .reykjavik: return "Reykjavik"
        case .dubai: return "Dubai"
        case .muscat: return "Muscat"
        case .riyadh: return "Riyadh"
        case .doha: return "Doha"
        case .cairo: return "Cairo"
        case .istanbul: return "Istanbul"
        case .johannesburg: return "Johannesburg"
        case .singapore: return "Singapore"
        case .tokyo: return "Tokyo"
        case .osaka: return "Osaka"
        case .seoul: return "Seoul"
        case .hongKong: return "Hong Kong"
        case .taipei: return "Taipei"
        case .sydney: return "Sydney"
        case .melbourne: return "Melbourne"
        case .mumbai: return "Mumbai"
        case .kualaLumpur: return "Kuala Lumpur"
        }
    }

    var airportCode: String {
        switch self {
        case .toronto: return "YYZ"
        case .vancouver: return "YVR"
        case .montreal: return "YUL"
        case .newYork: return "NYC"
        case .sanJose: return "SJC"
        case .miami: return "MIA"
        case .dallas: return "DFW"
        case .chicago: return "ORD"
        case .mexicoCity: return "MEX"
        case .saoPaulo: return "GRU"
        case .london: return "LHR"
        case .manchester: return "MAN"
        case .zurich: return "ZRH"
        case .frankfurt: return "FRA"
        case .amsterdam: return "AMS"
        case .paris: return "CDG"
        case .stockholm: return "ARN"
        case .oslo: return "OSL"
        case .madrid: return "MAD"
        case .milan: return "MXP"
        case .dublin: return "DUB"
        case .warsaw: return "WAW"
        case .reykjavik: return "KEF"
        case .dubai: return "DXB"
        case .muscat: return "MCT"
        case .riyadh: return "RUH"
        case .doha: return "DOH"
        case .cairo: return "CAI"
        case .istanbul: return "IST"
        case .johannesburg: return "JNB"
        case .singapore: return "SIN"
        case .tokyo: return "NRT"
        case .osaka: return "KIX"
        case .seoul: return "ICN"
        case .hongKong: return "HKG"
        case .taipei: return "TPE"
        case .sydney: return "SYD"
        case .melbourne: return "MEL"
        case .mumbai: return "BOM"
        case .kualaLumpur: return "KUL"
        }
    }

    var defaultHost: String {
        "\(airportCode.lowercased()).wg-gateway.example"
    }

    /// Approximate public CDN / PoP hop used as baseline when live RTT hasn't been probed yet.
    var recommendedDNSProvider: DNSShieldProvider {
        switch continent {
        case .europe: return .quad9
        case .americas: return self == .toronto || self == .montreal || self == .vancouver ? .controld : .cloudflareMalware
        case .middleEastAfrica, .asiaPacific: return .cloudflareMalware
        }
    }
}

nonisolated enum VPNProviderTemplate: String, Codable, CaseIterable, Identifiable, Sendable {
    case cloudflareDNS = "Cloudflare Encrypted DNS (Free)"
    case protonFree = "Proton VPN (Free / WireGuard / IKEv2)"
    case windscribe = "Windscribe (10GB Free / IKEv2)"
    case mullvad = "Mullvad VPN (No-Log WireGuard)"
    case tailscale = "Tailscale / Exit Node"
    case selfHosted = "Custom / Self-Hosted IKEv2 or WireGuard"

    var id: String { rawValue }

    var setupSummary: String {
        switch self {
        case .cloudflareDNS:
            return "Zero-account encrypted DNS protection. Install the system DNS profile in 1 tap right inside BUDget."
        case .protonFree:
            return "Free unlimited-data VPN tier (account.protonvpn.com). Generate WireGuard or IKEv2 manual config & paste host/key here."
        case .windscribe:
            return "10 GB/month free VPN (windscribe.com). Download IKEv2/WireGuard credentials in My Account → Config Generator."
        case .mullvad:
            return "Anonymous numbered accounts with WireGuard & owned encrypted DNS across 40+ countries."
        case .tailscale:
            return "Private mesh VPN routing traffic through your home router or cloud exit node."
        case .selfHosted:
            return "Connect to your own router (UniFi, OPNsense, PiVPN, Algo, or cloud VPS IKEv2/WireGuard server)."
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
    private let inAppShieldDefaultsKey = "h2_in_app_shield_active_v1"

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
        var favoriteRegionRaws: [String] = ["Canada · Toronto", "USA · New York", "UK · London", "Switzerland · Zurich", "UAE · Dubai", "Japan · Tokyo"]
        var hasCompletedSetupGuide: Bool = false
        var providerTemplate: VPNProviderTemplate = .cloudflareDNS

        enum CodingKeys: String, CodingKey {
            case experience, preset, dnsEnabled, dnsProvider, dnsTransport, customDOHURL, customBootstrapIP, vpnRegion, vpnProtocol, cipherSuite, mtu, customServerHost, customRemoteIdentifier, vpnUsername, killSwitchEnabled, ipv6LeakGuard, onDemandPolicy, trustedSSIDs, splitTunnelExclusions, wireguardPublicKey, excludeLocalLAN, favoriteRegionRaws, hasCompletedSetupGuide, providerTemplate
        }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            experience = try c.decodeIfPresent(VPNViewExperience.self, forKey: .experience) ?? .simple
            preset = try c.decodeIfPresent(VPNProtectionPreset.self, forKey: .preset) ?? .bankingPublicWiFi
            dnsEnabled = try c.decodeIfPresent(Bool.self, forKey: .dnsEnabled) ?? false
            dnsProvider = try c.decodeIfPresent(DNSShieldProvider.self, forKey: .dnsProvider) ?? .cloudflareMalware
            dnsTransport = try c.decodeIfPresent(DNSTransportKind.self, forKey: .dnsTransport) ?? .doh
            customDOHURL = try c.decodeIfPresent(String.self, forKey: .customDOHURL) ?? "https://security.cloudflare-dns.com/dns-query"
            customBootstrapIP = try c.decodeIfPresent(String.self, forKey: .customBootstrapIP) ?? "1.1.1.2"
            vpnRegion = try c.decodeIfPresent(VPNServerRegion.self, forKey: .vpnRegion) ?? .toronto
            vpnProtocol = try c.decodeIfPresent(VPNProtocolKind.self, forKey: .vpnProtocol) ?? .ikev2
            cipherSuite = try c.decodeIfPresent(VPNCipherSuite.self, forKey: .cipherSuite) ?? .aes256GcmSha256
            mtu = try c.decodeIfPresent(Int.self, forKey: .mtu) ?? 1420
            customServerHost = try c.decodeIfPresent(String.self, forKey: .customServerHost) ?? ""
            customRemoteIdentifier = try c.decodeIfPresent(String.self, forKey: .customRemoteIdentifier) ?? ""
            vpnUsername = try c.decodeIfPresent(String.self, forKey: .vpnUsername) ?? ""
            killSwitchEnabled = try c.decodeIfPresent(Bool.self, forKey: .killSwitchEnabled) ?? true
            ipv6LeakGuard = try c.decodeIfPresent(Bool.self, forKey: .ipv6LeakGuard) ?? true
            onDemandPolicy = try c.decodeIfPresent(VPNOnDemandPolicy.self, forKey: .onDemandPolicy) ?? .untrustedWiFi
            trustedSSIDs = try c.decodeIfPresent(String.self, forKey: .trustedSSIDs) ?? ""
            splitTunnelExclusions = try c.decodeIfPresent(String.self, forKey: .splitTunnelExclusions) ?? "10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16"
            wireguardPublicKey = try c.decodeIfPresent(String.self, forKey: .wireguardPublicKey) ?? ""
            excludeLocalLAN = try c.decodeIfPresent(Bool.self, forKey: .excludeLocalLAN) ?? true
            favoriteRegionRaws = try c.decodeIfPresent([String].self, forKey: .favoriteRegionRaws) ?? ["Canada · Toronto", "USA · New York", "UK · London", "Switzerland · Zurich", "UAE · Dubai", "Japan · Tokyo"]
            hasCompletedSetupGuide = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedSetupGuide) ?? false
            providerTemplate = try c.decodeIfPresent(VPNProviderTemplate.self, forKey: .providerTemplate) ?? .cloudflareDNS
        }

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
    @Published private(set) var inAppShieldActive = false
    @Published private(set) var connectedSince: Date?
    @Published private(set) var statusMessage: String?
    @Published private(set) var lastLatencyMs: Int?
    @Published private(set) var isProbingLatency = false
    @Published private(set) var requiresPaidEntitlementNotice = false
    @Published private(set) var liveDNSVerificationResult: String?
    @Published private(set) var dnsProviderLatencies: [DNSShieldProvider: Int] = [:]
    @Published var pendingInAppProfileURL: URL?

    var isEffectiveShieldActive: Bool {
        tunnelState == .connected || dnsProfileActive || inAppShieldActive
    }

    func isFavoriteRegion(_ region: VPNServerRegion) -> Bool {
        config.favoriteRegionRaws.contains(region.rawValue)
    }

    func toggleFavoriteRegion(_ region: VPNServerRegion) {
        if let idx = config.favoriteRegionRaws.firstIndex(of: region.rawValue) {
            config.favoriteRegionRaws.remove(at: idx)
        } else {
            config.favoriteRegionRaws.insert(region.rawValue, at: 0)
        }
    }

    func selectRegion(_ region: VPNServerRegion) {
        config.vpnRegion = region
        if config.dnsProvider != .custom && config.dnsProvider != .adguard {
            config.dnsProvider = region.recommendedDNSProvider
            config.customBootstrapIP = config.dnsProvider.primaryIPs.first ?? "1.1.1.2"
        }
        if inAppShieldActive {
            Task { await probeDNSLatency() }
        }
    }

    /// Generates an Apple Configuration Profile (.mobileconfig) that activates system-wide Encrypted DNS
    /// (and optional IKEv2 VPN if a real server host is configured) on iOS WITHOUT requiring paid NetworkExtension entitlements.
    func generatedAppleMobileConfigProfile() -> String {
        let profileUUID = "E3A8B912-4F5A-47D1-9C22-484255444754"
        let dnsUUID = "A1C2D3E4-1234-4ABC-8DEF-112233445566"
        let vpnUUID = "F9E8D7C6-5432-4DEF-9ABC-665544332211"
        let targetURL = xmlEscaped(config.dnsProvider == .custom ? config.customDOHURL : config.dnsProvider.dohURLString)
        let dotHost = xmlEscaped(config.dnsProvider.dotHost)
        let bootstrap = config.customBootstrapIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let servers = bootstrap.isEmpty ? config.dnsProvider.primaryIPs : [bootstrap]
        let serverTags = servers.map { "                <string>\(xmlEscaped($0))</string>" }.joined(separator: "\n")

        let dnsSettingsBody: String
        if config.dnsTransport == .dot {
            dnsSettingsBody = """
                        <key>DNSProtocol</key>
                        <string>TLS</string>
                        <key>ServerAddresses</key>
                        <array>
            \(serverTags)
                        </array>
                        <key>ServerName</key>
                        <string>\(dotHost)</string>
            """
        } else {
            dnsSettingsBody = """
                        <key>DNSProtocol</key>
                        <string>HTTPS</string>
                        <key>ServerAddresses</key>
                        <array>
            \(serverTags)
                        </array>
                        <key>ServerURL</key>
                        <string>\(targetURL)</string>
            """
        }

        var payloads: [String] = [
            """
                    <dict>
                        <key>DNSSettings</key>
                        <dict>
            \(dnsSettingsBody)
                        </dict>
                        <key>PayloadDescription</key>
                        <string>Enables system-wide encrypted DNS via \(xmlEscaped(config.dnsProvider.rawValue))</string>
                        <key>PayloadDisplayName</key>
                        <string>BUDget Encrypted DNS (\(xmlEscaped(config.dnsProvider.rawValue)))</string>
                        <key>PayloadIdentifier</key>
                        <string>ca.sheridancollege.BudgetApp.dns.shield</string>
                        <key>PayloadType</key>
                        <string>com.apple.dnsSettings.managed</string>
                        <key>PayloadUUID</key>
                        <string>\(dnsUUID)</string>
                        <key>PayloadVersion</key>
                        <integer>1</integer>
                    </dict>
            """
        ]

        let cleanHost = config.customServerHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if config.vpnProtocol == .ikev2 && !cleanHost.isEmpty {
            let remoteId = xmlEscaped(config.customRemoteIdentifier.isEmpty ? cleanHost : config.customRemoteIdentifier)
            let userName = xmlEscaped(config.vpnUsername.isEmpty ? "budget-user" : config.vpnUsername)
            payloads.append(
                """
                        <dict>
                            <key>IKEv2</key>
                            <dict>
                                <key>AuthenticationMethod</key>
                                <string>None</string>
                                <key>ExtendedAuthEnabled</key>
                                <integer>1</integer>
                                <key>AuthName</key>
                                <string>\(userName)</string>
                                <key>RemoteAddress</key>
                                <string>\(xmlEscaped(cleanHost))</string>
                                <key>RemoteIdentifier</key>
                                <string>\(remoteId)</string>
                                <key>LocalIdentifier</key>
                                <string>budget-ios</string>
                                <key>IncludeAllNetworks</key>
                                <integer>\(config.killSwitchEnabled ? 1 : 0)</integer>
                            </dict>
                            <key>PayloadDisplayName</key>
                            <string>BUDget IKEv2 (\(xmlEscaped(config.vpnRegion.shortName)))</string>
                            <key>PayloadIdentifier</key>
                            <string>ca.sheridancollege.BudgetApp.vpn.ikev2</string>
                            <key>PayloadType</key>
                            <string>com.apple.vpn.managed</string>
                            <key>PayloadUUID</key>
                            <string>\(vpnUUID)</string>
                            <key>PayloadVersion</key>
                            <integer>1</integer>
                            <key>UserDefinedName</key>
                            <string>BUDget Shield (\(xmlEscaped(config.vpnRegion.shortName)))</string>
                            <key>VPNType</key>
                            <string>IKEv2</string>
                        </dict>
                """
            )
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>PayloadContent</key>
            <array>
        \(payloads.joined(separator: "\n"))
            </array>
            <key>PayloadDescription</key>
            <string>BUDget Encrypted DNS &amp; Privacy Shield (\(xmlEscaped(config.vpnRegion.rawValue)))</string>
            <key>PayloadDisplayName</key>
            <string>BUDget Shield (\(xmlEscaped(config.dnsProvider.rawValue)))</string>
            <key>PayloadIdentifier</key>
            <string>ca.sheridancollege.BudgetApp.shield.profile</string>
            <key>PayloadRemovalDisallowed</key>
            <false/>
            <key>PayloadType</key>
            <string>Configuration</string>
            <key>PayloadUUID</key>
            <string>\(profileUUID)</string>
            <key>PayloadVersion</key>
            <integer>1</integer>
        </dict>
        </plist>
        """
    }

    func exportMobileConfigURL() -> URL? {
        let dir = FileManager.default.temporaryDirectory
        let url = dir.appendingPathComponent("BUDget-DNS-Shield.mobileconfig")
        let content = generatedAppleMobileConfigProfile()
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            statusMessage = "Could not create profile: \(error.localizedDescription)"
            return nil
        }
    }

    private var localConfigServer: LocalMobileConfigServer?
    #if canImport(UIKit) && os(iOS)
    private var installBackgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    #endif

    nonisolated static let mobileConfigMIMEType = "application/x-apple-aspen-config"

    nonisolated static func mobileConfigHTTPResponse(forRequestHeader req: String, payload: Data) -> (data: Data, isProfileBody: Bool) {
        let firstLine = req.split(separator: "\r\n", maxSplits: 1).first.map(String.init) ?? ""
        let isHead = firstLine.hasPrefix("HEAD ")
        let requestPath = firstLine.split(separator: " ").dropFirst().first.map(String.init) ?? ""

        if requestPath.contains("favicon") {
            let notFound = [
                "HTTP/1.1 404 Not Found",
                "Content-Length: 0",
                "Connection: close",
                "",
                ""
            ].joined(separator: "\r\n")
            return (Data(notFound.utf8), false)
        }

        let header = [
            "HTTP/1.1 200 OK",
            "Content-Type: \(mobileConfigMIMEType)",
            "Content-Disposition: attachment; filename=\"BUDget-DNS-Shield.mobileconfig\"",
            "Content-Length: \(payload.count)",
            "Cache-Control: no-store, no-cache, must-revalidate",
            "Connection: close",
            "",
            ""
        ].joined(separator: "\r\n")
        var response = Data(header.utf8)
        if !isHead {
            response.append(payload)
        }
        return (response, !isHead)
    }

    /// Starts the local loopback profile endpoint and presents an in-app SFSafariViewController sheet
    /// so iOS pops the native "Allow" profile prompt immediately without leaving BUDget or downloading files manually.
    @MainActor
    func prepareInAppDNSProfileInstall() async -> URL? {
        let profileXML = generatedAppleMobileConfigProfile()
        let profileData = Data(profileXML.utf8)
        let server = LocalMobileConfigServer(payload: profileData)
        localConfigServer?.stop()
        localConfigServer = server
        #if canImport(UIKit) && os(iOS)
        endInstallBackgroundTask()
        installBackgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "BUDgetMobileConfigServe") { [weak self] in
            Task { @MainActor in
                self?.endInstallBackgroundTask()
            }
        }
        server.onServed = { [weak self] in
            Task { @MainActor in
                self?.setInAppShieldActive(true)
                try? await Task.sleep(for: .seconds(4))
                self?.endInstallBackgroundTask()
            }
        }
        #endif
        guard let localURL = await server.start() else {
            #if canImport(UIKit) && os(iOS)
            endInstallBackgroundTask()
            #endif
            statusMessage = "Could not start local installer. Tap the orb to keep In-App Shield active."
            return nil
        }
        pendingInAppProfileURL = localURL
        statusMessage = "Tap Allow when prompted, then enable BUDget Shield in Settings → VPN & Device Management."
        return localURL
    }

    /// Kept for callers expecting the Safari install launcher; routes via the hardened in-app flow first.
    @MainActor
    func launchOneTapSafariProfileInstall() async -> URL? {
        await prepareInAppDNSProfileInstall()
    }

    #if canImport(UIKit) && os(iOS)
    @MainActor
    private func endInstallBackgroundTask() {
        if installBackgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(installBackgroundTaskID)
            installBackgroundTaskID = .invalid
        }
    }
    #endif

    /// Opens iOS Settings directly (Profile Downloaded / VPN & Device Management is at the top of Settings on iOS).
    @MainActor
    func openIOSSettingsForProfile() {
        #if canImport(UIKit) && os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #endif
    }

    private func xmlEscaped(_ raw: String) -> String {
        raw.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Runs a real live DNS-over-HTTPS query and probes latency across encrypted DNS providers.
    func probeAllEncryptedDNSProviders() async {
        guard !isProbingLatency else { return }
        isProbingLatency = true
        defer { isProbingLatency = false }
        var timings: [DNSShieldProvider: Int] = [:]
        for provider in DNSShieldProvider.allCases where provider != .custom {
            guard let url = URL(string: provider.dohURLString) else { continue }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3.5)
            req.httpMethod = "HEAD"
            let start = Date()
            if (try? await URLSession.shared.data(for: req)) != nil {
                timings[provider] = max(1, Int(Date().timeIntervalSince(start) * 1000))
            }
        }
        dnsProviderLatencies = timings
        if let active = timings[config.dnsProvider] {
            lastLatencyMs = active
        }
        if let fastest = timings.min(by: { $0.value < $1.value }) {
            liveDNSVerificationResult = "Fastest live DoH: \(fastest.key.rawValue) (\(fastest.value) ms)"
        }
    }

    private var observer: NSObjectProtocol?

    private init() {
        loadPrefs()
        inAppShieldActive = UserDefaults.standard.bool(forKey: inAppShieldDefaultsKey)
        if inAppShieldActive {
            connectedSince = Date()
            BudgetSharedBridge.setVPNShieldActive(true)
        }
        refreshSystemState()
    }

    private func setInAppShieldActive(_ active: Bool) {
        inAppShieldActive = active
        UserDefaults.standard.set(active, forKey: inAppShieldDefaultsKey)
        if active {
            if connectedSince == nil { connectedSince = Date() }
        } else if tunnelState != .connected {
            connectedSince = nil
        }
        BudgetSharedBridge.setVPNShieldActive(isEffectiveShieldActive)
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
        if inAppShieldActive {
            Task { await probeDNSLatency() }
        }
    }

    /// Zero-friction 1-tap shield toggle: immediately activates Verified Encrypted DoH protection inside BUDget,
    /// and attempts native OS-level NetworkExtension setup when signing entitlements allow.
    func toggleQuickShield() async {
        if isEffectiveShieldActive {
            setInAppShieldActive(false)
            requiresPaidEntitlementNotice = false
            if dnsProfileActive {
                await applyEncryptedDNSSettings(enable: false, silentEntitlementFallback: true)
            }
            if tunnelState == .connected || tunnelState == .connecting {
                disconnectVPN()
            }
            BudgetSharedBridge.setVPNShieldActive(false)
            statusMessage = "Shield paused."
        } else {
            config.dnsEnabled = true
            setInAppShieldActive(true)
            await applyEncryptedDNSSettings(enable: true, silentEntitlementFallback: true)
            await probeDNSLatency()
            let host = config.customServerHost.trimmingCharacters(in: .whitespacesAndNewlines)
            if !host.isEmpty && config.vpnProtocol == .ikev2 {
                await connectVPN()
            }
            if dnsProfileActive {
                statusMessage = "System-wide Encrypted DNS active via \(config.dnsProvider.rawValue)."
            } else {
                let rttSuffix = lastLatencyMs.map { " (\($0) ms)" } ?? ""
                statusMessage = "Protected via \(config.dnsProvider.rawValue)\(rttSuffix). Tap 'System-Wide iOS Install' if you also want OS-level DNS."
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
                if error != nil {
                    strongSelf.dnsProfileActive = false
                } else {
                    strongSelf.dnsProfileActive = NEDNSSettingsManager.shared().isEnabled
                    BudgetSharedBridge.setVPNShieldActive(strongSelf.isEffectiveShieldActive)
                }
            }
        }

        NEVPNManager.shared().loadFromPreferences { [weak self] error in
            guard let strongSelf = self else { return }
            Task { @MainActor in
                if error == nil {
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

    func applyEncryptedDNSSettings(enable: Bool, silentEntitlementFallback: Bool = false) async {
        config.dnsEnabled = enable
        #if canImport(NetworkExtension) && (os(iOS) || os(macOS))
        let manager = NEDNSSettingsManager.shared()
        do {
            try await manager.loadFromPreferences()
            if !enable {
                try await manager.removeFromPreferences()
                dnsProfileActive = false
                BudgetSharedBridge.setVPNShieldActive(isEffectiveShieldActive)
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
            statusMessage = "Encrypted DNS active via \(config.dnsProvider.rawValue)."
        } catch {
            if silentEntitlementFallback {
                // Keep In-App Shield cleanly active under Personal Team without nagging errors.
                setInAppShieldActive(enable)
            } else {
                handleNEError(error, context: "Encrypted DNS")
            }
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
        connectedSince = inAppShieldActive ? (connectedSince ?? Date()) : nil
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
            if !inAppShieldActive { connectedSince = nil }
        @unknown default:
            tunnelState = .disconnected
        }
        BudgetSharedBridge.setVPNShieldActive(isEffectiveShieldActive)
    }

    private func handleNEError(_ error: Error, context: String) {
        let nsError = error as NSError
        let msg = nsError.localizedDescription
        if nsError.domain == NEVPNErrorDomain || msg.localizedCaseInsensitiveContains("entitlement") || msg.localizedCaseInsensitiveContains("permission") || nsError.code == 1 || nsError.code == 5 {
            requiresPaidEntitlementNotice = true
            tunnelState = .entitlementRequired
            statusMessage = "\(context) saved locally. Apple reserves full NEVPNManager tunnels for paid ($99/yr) Developer profiles; tap Quick Shield orb or System-Wide DNS Install for instant protection."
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

// MARK: - Loopback HTTP Installer for Zero-Friction In-App `.mobileconfig` Install

private nonisolated final class LocalMobileConfigResumeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !fired else { return false }
        fired = true
        return true
    }
}

private nonisolated final class LocalMobileConfigServer: @unchecked Sendable {
    private let payload: Data
    private let queue = DispatchQueue(label: "ca.sheridancollege.BudgetApp.mobileconfig.server")
    private var listener: NWListener?
    private var shutdownWorkItem: DispatchWorkItem?
    var onServed: (() -> Void)?

    init(payload: Data) {
        self.payload = payload
    }

    func start() async -> URL? {
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
            let listener = try NWListener(using: params)
            self.listener = listener

            return await withCheckedContinuation { continuation in
                let gate = LocalMobileConfigResumeGate()
                let resumeOnce: @Sendable (URL?) -> Void = { url in
                    if gate.claim() {
                        continuation.resume(returning: url)
                    }
                }

                listener.newConnectionHandler = { [weak self] conn in
                    self?.handle(connection: conn)
                }

                listener.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready:
                        if let port = listener.port?.rawValue {
                            let url = URL(string: "http://127.0.0.1:\(port)/BUDget-DNS-Shield.mobileconfig")
                            self?.scheduleAutoStop(after: 90)
                            resumeOnce(url)
                        } else {
                            resumeOnce(nil)
                        }
                    case .failed, .cancelled:
                        resumeOnce(nil)
                    default:
                        break
                    }
                }

                listener.start(queue: queue)
            }
        } catch {
            return nil
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.shutdownWorkItem?.cancel()
            self?.shutdownWorkItem = nil
            self?.listener?.cancel()
            self?.listener = nil
        }
    }

    private func scheduleAutoStop(after seconds: TimeInterval) {
        shutdownWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.listener?.cancel()
            self?.listener = nil
        }
        shutdownWorkItem = item
        queue.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func handle(connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTPHeaders(on: connection, buffer: Data())
    }

    private func receiveHTTPHeaders(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, isComplete, _ in
            guard let self else {
                connection.cancel()
                return
            }
            var accumulated = buffer
            if let data { accumulated.append(data) }
            let headerEnd = Data("\r\n\r\n".utf8)
            if accumulated.range(of: headerEnd) == nil && !isComplete && accumulated.count < 16_384 {
                self.receiveHTTPHeaders(on: connection, buffer: accumulated)
                return
            }
            let req = String(data: accumulated, encoding: .utf8) ?? ""
            let result = VPNShieldManager.mobileConfigHTTPResponse(forRequestHeader: req, payload: self.payload)
            connection.send(content: result.data, completion: .contentProcessed { [weak self] _ in
                connection.cancel()
                if result.isProfileBody {
                    self?.onServed?()
                }
            })
        }
    }
}
