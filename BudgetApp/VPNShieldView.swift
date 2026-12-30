import SwiftUI

struct VPNShieldView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vpn = VPNShieldManager.shared

    @State private var sharedSecretInput = ""
    @State private var passwordInput = ""

    private var isShieldActive: Bool {
        vpn.tunnelState == .connected || vpn.dnsProfileActive
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 16) {
                        shieldHeaderCard

                        if vpn.requiresPaidEntitlementNotice {
                            entitlementBanner
                        }

                        if let msg = vpn.statusMessage {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "info.circle.fill").foregroundStyle(store.activeAccent.inkHighlight)
                                Text(msg).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
                        }

                        encryptedDNSSection
                        vpnTunnelSection
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("VPN & DNS Shield"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } }
            }
            .onAppear { vpn.refreshSystemState() }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var shieldHeaderCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill((isShieldActive ? Color.green : store.activeAccent.primary).opacity(0.18))
                    .frame(width: 96, height: 96)
                Circle()
                    .stroke(isShieldActive ? Color.green : store.activeAccent.inkHighlight.opacity(0.45), lineWidth: 2)
                    .frame(width: 96, height: 96)
                Image(systemName: isShieldActive ? "checkmark.shield.fill" : "network.badge.shield.half.filled")
                    .font(.system(size: 40))
                    .foregroundStyle(isShieldActive ? Color.green : store.activeAccent.inkHighlight)
            }

            VStack(spacing: 4) {
                Text(vpn.tunnelState == .connected ? "VPN & Banking Shield Active" : (vpn.dnsProfileActive ? "Encrypted DNS Shield Active" : "Network Shield Ready"))
                    .font(.title3.bold())
                Text(vpn.tunnelState == .connected
                     ? "\(vpn.config.vpnRegion.flag) \(vpn.config.vpnRegion.rawValue) · Kill Switch \(vpn.config.killSwitchEnabled ? "On" : "Off")"
                     : vpn.config.dnsProvider.tagline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if let since = vpn.connectedSince, vpn.tunnelState == .connected {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let secs = max(0, Int(ctx.date.timeIntervalSince(since)))
                    Text(String(format: "Session Uptime: %02d:%02d:%02d", secs / 3600, (secs % 3600) / 60, secs % 60))
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(.green)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
    }

    private var entitlementBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text("Apple Developer Capability Required")
                    .font(.subheadline.bold())
                    .foregroundStyle(.orange)
                Text("BUDget's NetworkExtension tunnel & DNS settings code is ready, and your configuration is saved locally. Binding an OS-level VPN/DNS profile on iOS requires enabling Personal VPN & Network Extensions under Signing & Capabilities with a paid Apple Developer provisioning profile.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.35), lineWidth: 1))
    }

    private var encryptedDNSSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Encrypted DNS (DoH)", systemImage: "lock.icloud.fill")
                    .font(.headline.bold())
                Spacer()
                Button(vpn.dnsProfileActive ? "Turn Off" : "Enable DNS") {
                    Task {
                        await vpn.applyEncryptedDNSSettings(enable: !vpn.dnsProfileActive)
                        if let pid = store.activeProfileId {
                            store.logSecurityEvent(.vpnConfigured, accountId: pid, detail: vpn.config.dnsProvider.rawValue)
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(vpn.dnsProfileActive ? .red : store.activeAccent.primary)
            }

            ForEach(DNSShieldProvider.allCases) { provider in
                let selected = vpn.config.dnsProvider == provider
                Button {
                    vpn.config.dnsProvider = provider
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(provider.rawValue).font(.subheadline.bold())
                            Text(provider.tagline).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? store.activeAccent.inkHighlight : .secondary)
                    }
                    .padding(10)
                    .background(selected ? store.activeAccent.primary.opacity(0.16) : Color.white.opacity(0.04), in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }

            if vpn.config.dnsProvider == .custom {
                TextField("Custom DoH URL (https://...)", text: $vpn.config.customDOHURL)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var vpnTunnelSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("IKEv2 / IPsec Banking VPN", systemImage: "server.rack")
                    .font(.headline.bold())
                Spacer()
                Text(vpn.tunnelState.rawValue)
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((vpn.tunnelState == .connected ? Color.green : Color.secondary).opacity(0.2), in: Capsule())
                    .foregroundStyle(vpn.tunnelState == .connected ? .green : .secondary)
            }

            Picker("Region", selection: $vpn.config.vpnRegion) {
                ForEach(VPNServerRegion.allCases) { region in
                    Text("\(region.flag) \(region.rawValue)").tag(region)
                }
            }
            .pickerStyle(.menu)

            VStack(spacing: 8) {
                TextField("VPN IKEv2 Server Host (e.g. vpn.yourdomain.com)", text: $vpn.config.customServerHost)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                TextField("Remote Identifier (optional)", text: $vpn.config.customRemoteIdentifier)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                TextField("Username", text: $vpn.config.vpnUsername)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                SecureField("Password / Token (stored in Keychain)", text: $passwordInput)
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                SecureField("Shared Secret (optional)", text: $sharedSecretInput)
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
            }

            Toggle("Kill Switch (Block non-VPN traffic)", isOn: $vpn.config.killSwitchEnabled)
                .tint(store.activeAccent.primary)
            Toggle("Auto-Connect on Wi-Fi (On-Demand)", isOn: $vpn.config.onDemandUntrustedWiFi)
                .tint(store.activeAccent.primary)
            Toggle("Allow Local Home Printer / AirPlay LAN", isOn: $vpn.config.excludeLocalLAN)
                .tint(store.activeAccent.primary)

            HStack(spacing: 12) {
                if vpn.tunnelState == .connected || vpn.tunnelState == .connecting {
                    Button(role: .destructive) {
                        vpn.disconnectVPN()
                    } label: {
                        Label("Disconnect VPN", systemImage: "stop.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        Task {
                            await vpn.connectVPN(sharedSecret: sharedSecretInput, password: passwordInput)
                            if let pid = store.activeProfileId {
                                store.logSecurityEvent(.vpnConfigured, accountId: pid, detail: "VPN connect attempt")
                            }
                        }
                    } label: {
                        Label("Connect Secure Tunnel", systemImage: "bolt.shield.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                }
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }
}
