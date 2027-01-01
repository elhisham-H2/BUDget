import SwiftUI

struct VPNShieldView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vpn = VPNShieldManager.shared

    @State private var sharedSecretInput = ""
    @State private var passwordInput = ""
    @State private var copiedConfigToast = false
    @State private var showingSetupGuide = false
    @State private var locationSearch = ""
    @State private var selectedContinentFilter: LocationFilter = .all

    enum LocationFilter: String, CaseIterable, Identifiable {
        case all = "All (40)"
        case favorites = "Favorites"
        case americas = "Americas"
        case europe = "Europe"
        case middleEastAfrica = "ME & Africa"
        case asiaPacific = "Asia-Pacific"
        var id: String { rawValue }
    }

    private var filteredRegions: [VPNServerRegion] {
        let query = locationSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let base: [VPNServerRegion] = VPNServerRegion.allCases.filter { region in
            switch selectedContinentFilter {
            case .all: return true
            case .favorites: return vpn.isFavoriteRegion(region)
            case .americas: return region.continent == .americas
            case .europe: return region.continent == .europe
            case .middleEastAfrica: return region.continent == .middleEastAfrica
            case .asiaPacific: return region.continent == .asiaPacific
            }
        }
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.rawValue.localizedCaseInsensitiveContains(query)
            || $0.shortName.localizedCaseInsensitiveContains(query)
            || $0.airportCode.localizedCaseInsensitiveContains(query)
            || $0.continent.rawValue.localizedCaseInsensitiveContains(query)
        }
    }

    private var isShieldActive: Bool {
        vpn.tunnelState == .connected || vpn.dnsProfileActive
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 16) {
                        modePicker

                        firstTimeSetupBanner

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

                        if vpn.config.experience == .simple {
                            simpleModeContent
                        } else {
                            nerdModeContent
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("VPN & DNS Shield"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        showingSetupGuide = true
                    } label: {
                        Image(systemName: "questionmark.circle.fill")
                    }
                    .accessibilityLabel(store.l("First-Time VPN Setup"))
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .sheet(isPresented: $showingSetupGuide) {
                VPNFirstTimeSetupSheet()
                    .environmentObject(store)
            }
            .onAppear { vpn.refreshSystemState() }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var firstTimeSetupBanner: some View {
        Button {
            H2Haptic.tap()
            showingSetupGuide = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: vpn.config.hasCompletedSetupGuide ? "book.closed.fill" : "sparkles.rectangle.stack.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.cyan)
                    .frame(width: 40, height: 40)
                    .background(Color.cyan.opacity(0.18), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(vpn.config.hasCompletedSetupGuide ? store.l("VPN & DNS Setup Guide") : store.l("First-Time Setup: How to Turn On Protection"))
                        .font(.subheadline.bold())
                        .foregroundStyle(H2Theme.primaryText)
                    Text(store.l("Step-by-step: Why iOS blocks raw tunnels, free Encrypted DNS (.mobileconfig), and WireGuard/IKEv2 setup."))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
            }
            .padding(12)
            .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
        }
        .buttonStyle(.plain)
    }

    private var modePicker: some View {
        Picker(store.l("Shield Mode"), selection: $vpn.config.experience) {
            Text("🛡️ \(store.l("Quick Shield"))").tag(VPNViewExperience.simple)
            Text("⚙️ \(store.l("Nerd Lab"))").tag(VPNViewExperience.nerd)
        }
        .pickerStyle(.segmented)
        .onChange(of: vpn.config.experience) { _, _ in H2Haptic.tap() }
    }

    // MARK: - Simple Mode ("For Noobs")

    private var simpleModeContent: some View {
        VStack(spacing: 16) {
            // Giant 1-tap glowing orb button
            VStack(spacing: 14) {
                Button {
                    H2Haptic.tap()
                    Task {
                        await vpn.toggleQuickShield()
                        if let pid = store.activeProfileId {
                            store.logSecurityEvent(.vpnConfigured, accountId: pid, detail: "Quick Shield: \(vpn.config.preset.rawValue)")
                        }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        (isShieldActive ? Color.green : store.activeAccent.primary).opacity(0.45),
                                        (isShieldActive ? Color.green : store.activeAccent.primary).opacity(0.06)
                                    ],
                                    center: .center,
                                    startRadius: 14,
                                    endRadius: 86
                                )
                            )
                            .frame(width: 168, height: 168)

                        Circle()
                            .stroke(isShieldActive ? Color.green : store.activeAccent.inkHighlight.opacity(0.7), lineWidth: 3)
                            .frame(width: 138, height: 138)

                        VStack(spacing: 6) {
                            Image(systemName: isShieldActive ? "checkmark.shield.fill" : "power")
                                .font(.system(size: 42, weight: .bold))
                                .foregroundStyle(isShieldActive ? Color.green : store.activeAccent.inkHighlight)
                            Text(isShieldActive ? store.l("PROTECTED") : store.l("TAP TO PROTECT"))
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(isShieldActive ? .green : H2Theme.primaryText)
                        }
                    }
                }
                .buttonStyle(.h2Press)

                VStack(spacing: 4) {
                    Text(isShieldActive ? store.l("Your connection is encrypted") : store.l("One tap protects your banking & Wi-Fi"))
                        .font(.headline.bold())
                    Text(vpn.config.preset.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                #if os(iOS)
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            H2Haptic.tap()
                            Task { _ = await vpn.launchOneTapSafariProfileInstall() }
                        } label: {
                            Label(store.l("1-Tap Install DNS Profile"), systemImage: "safari.fill")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)

                        Button {
                            H2Haptic.tap()
                            vpn.openIOSSettingsForProfile()
                        } label: {
                            Label(store.l("iOS Settings"), systemImage: "gear")
                                .font(.caption.bold())
                                .frame(minHeight: 36)
                        }
                        .buttonStyle(.bordered)
                    }

                    if let profileURL = vpn.exportMobileConfigURL() {
                        ShareLink(item: profileURL, preview: SharePreview("BUDget-DNS-Shield.mobileconfig")) {
                            Label(store.l("Save / AirDrop .mobileconfig Profile"), systemImage: "square.and.arrow.down")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }
                        .buttonStyle(.bordered)
                        .tint(store.activeAccent.inkHighlight)
                    }
                }
                #endif

                if let since = vpn.connectedSince, vpn.tunnelState == .connected {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let secs = max(0, Int(ctx.date.timeIntervalSince(since)))
                        Text(String(format: "Uptime %02d:%02d:%02d", secs / 3600, (secs % 3600) / 60, secs % 60))
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .h2ObsidianCard(cornerRadius: 24, accent: store.activeAccent)

            // 3 Plain-English Presets
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l("Pick Protection Level"))
                    .h2Heading()

                ForEach(VPNProtectionPreset.allCases) { preset in
                    let selected = vpn.config.preset == preset
                    let tint = Color(hex: preset.colorHex) ?? store.activeAccent.inkHighlight
                    Button {
                        H2Haptic.tap()
                        withAnimation(.snappy) { vpn.applyPreset(preset) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: preset.icon)
                                .font(.title3.bold())
                                .foregroundStyle(tint)
                                .frame(width: 42, height: 42)
                                .background(tint.opacity(0.18), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l(preset.rawValue))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(store.l(preset.summary))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? tint : .secondary)
                        }
                        .padding(12)
                        .background(selected ? tint.opacity(0.16) : H2Theme.obsidianSurface, in: .rect(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(selected ? tint.opacity(0.6) : H2Theme.subtleStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

            // 1-tap country / city location picker (40 global locations)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.l("Server Location (40 Cities)"))
                        .h2Heading()
                    Spacer()
                    Text("\(vpn.config.vpnRegion.flag) \(vpn.config.vpnRegion.shortName) · \(vpn.config.vpnRegion.airportCode)")
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(store.l("Search country, city, or code (e.g. Tokyo, ZRH)..."), text: $locationSearch)
                        .h2Autocap(.never)
                        .autocorrectionDisabled()
                    if !locationSearch.isEmpty {
                        Button { locationSearch = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(LocationFilter.allCases) { tab in
                            let on = selectedContinentFilter == tab
                            Button {
                                H2Haptic.tap()
                                selectedContinentFilter = tab
                            } label: {
                                Text(store.l(tab.rawValue))
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(on ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], spacing: 8) {
                    ForEach(filteredRegions) { region in
                        let selected = vpn.config.vpnRegion == region
                        let isFav = vpn.isFavoriteRegion(region)
                        HStack(spacing: 6) {
                            Button {
                                H2Haptic.tap()
                                vpn.selectRegion(region)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(region.flag)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(region.shortName)
                                            .font(.caption.bold())
                                            .lineLimit(1)
                                        Text(region.airportCode)
                                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button {
                                H2Haptic.tap()
                                vpn.toggleFavoriteRegion(region)
                            } label: {
                                Image(systemName: isFav ? "star.fill" : "star")
                                    .font(.caption2)
                                    .foregroundStyle(isFav ? .yellow : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 8)
                        .background(selected ? store.activeAccent.primary.opacity(0.28) : H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? store.activeAccent.inkHighlight : .clear, lineWidth: 1))
                        .foregroundStyle(H2Theme.primaryText)
                    }
                }

                if let url = vpn.exportMobileConfigURL() {
                    VStack(alignment: .leading, spacing: 8) {
                        Divider().opacity(0.35)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Works Without Paid Apple Dev Account"))
                                    .font(.caption.bold())
                                    .foregroundStyle(.green)
                                Text(store.l("Export & install Apple .mobileconfig Encrypted DNS profile directly in iOS Settings."))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            ShareLink(item: url) {
                                Label(store.l("Install Profile"), systemImage: "arrow.down.doc.fill")
                                    .font(.caption.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)

            // Live Encrypted DNS Tester Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(store.l("Encrypted DNS Health Check"), systemImage: "bolt.horizontal.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.cyan)
                    Spacer()
                    Button {
                        Task { await vpn.probeAllEncryptedDNSProviders() }
                    } label: {
                        if vpn.isProbingLatency {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(store.l("Test Fastest"))
                                .font(.caption.bold())
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.cyan)
                }
                if let res = vpn.liveDNSVerificationResult {
                    Text(res)
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                } else {
                    Text(store.l("Pings all 7 global encrypted DNS resolvers (Cloudflare, Quad9, AdGuard, Mullvad, Control D, CleanBrowsing) to find your lowest latency."))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
    }

    // MARK: - Nerd Lab Mode

    private var nerdModeContent: some View {
        VStack(spacing: 16) {
            nerdDiagnosticsCard
            nerdDNSCard
            nerdTunnelCryptoCard
            nerdRoutingAndOnDemandCard
            nerdConfigExportCard
        }
    }

    private var nerdDiagnosticsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Live Telemetry & Diagnostics"), systemImage: "waveform.path.ecg")
                    .font(.headline.bold())
                Spacer()
                Button {
                    Task { await vpn.probeDNSLatency() }
                } label: {
                    if vpn.isProbingLatency {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(store.l("Ping DoH"), systemImage: "bolt.horizontal.fill")
                            .font(.caption.bold())
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }

            HStack(spacing: 10) {
                statPill(label: "Tunnel", value: vpn.tunnelState.rawValue, tint: vpn.tunnelState == .connected ? .green : .orange)
                statPill(label: "DNS", value: vpn.dnsProfileActive ? "Active" : "Idle", tint: vpn.dnsProfileActive ? .green : .secondary)
                statPill(label: "MTU", value: "\(vpn.config.mtu) B", tint: store.activeAccent.inkHighlight)
                statPill(label: "RTT", value: vpn.lastLatencyMs.map { "\($0) ms" } ?? "—", tint: .cyan)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private func statPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.caption.bold()).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
    }

    private var nerdDNSCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(store.l("Encrypted DNS (DoH / DoT)"), systemImage: "lock.icloud.fill")
                    .font(.headline.bold())
                Spacer()
                Button(vpn.dnsProfileActive ? store.l("Disable") : store.l("Apply DNS")) {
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

            Picker(store.l("Transport"), selection: $vpn.config.dnsTransport) {
                ForEach(DNSTransportKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .pickerStyle(.segmented)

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

            TextField("Bootstrap Resolver IP (e.g. 1.1.1.2 or 9.9.9.9)", text: $vpn.config.customBootstrapIP)
                .font(.system(.caption, design: .monospaced))
                .padding(10)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var nerdTunnelCryptoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.l("Tunnel Protocol & Cryptography"), systemImage: "cpu.fill")
                .font(.headline.bold())

            Picker("Protocol", selection: $vpn.config.vpnProtocol) {
                ForEach(VPNProtocolKind.allCases) { proto in
                    Text(proto.rawValue).tag(proto)
                }
            }
            .pickerStyle(.menu)

            Picker("Cipher Suite & DH", selection: $vpn.config.cipherSuite) {
                ForEach(VPNCipherSuite.allCases) { cipher in
                    Text(cipher.rawValue).tag(cipher)
                }
            }
            .pickerStyle(.menu)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Packet MTU: \(vpn.config.mtu) bytes").font(.caption.bold())
                    Spacer()
                    ForEach([1280, 1420, 1500], id: \.self) { val in
                        Button("\(val)") { vpn.config.mtu = val }
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(vpn.config.mtu == val ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                    }
                }
                Slider(
                    value: Binding(get: { Double(vpn.config.mtu) }, set: { vpn.config.mtu = Int($0) }),
                    in: 1280...1500,
                    step: 10
                )
                .tint(store.activeAccent.primary)
            }

            Picker("Region", selection: $vpn.config.vpnRegion) {
                ForEach(VPNServerRegion.allCases) { region in
                    Text("\(region.flag) \(region.rawValue)").tag(region)
                }
            }
            .pickerStyle(.menu)

            VStack(spacing: 8) {
                TextField("Server Endpoint Hostname", text: $vpn.config.customServerHost)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                if vpn.config.vpnProtocol == .wireguardProfile {
                    TextField("WireGuard Peer Public Key (Base64)", text: $vpn.config.wireguardPublicKey)
                        .font(.system(.caption, design: .monospaced))
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                } else {
                    TextField("Remote Identifier (optional)", text: $vpn.config.customRemoteIdentifier)
                        .h2EmailKeyboard()
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    TextField("Username", text: $vpn.config.vpnUsername)
                        .h2EmailKeyboard()
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    SecureField("Password / EAP Token (Keychain)", text: $passwordInput)
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                    SecureField("IKEv2 Shared Secret (optional)", text: $sharedSecretInput)
                        .padding(10)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                }
            }

            if vpn.tunnelState == .connected || vpn.tunnelState == .connecting {
                Button(role: .destructive) {
                    vpn.disconnectVPN()
                } label: {
                    Label("Disconnect VPN Tunnel", systemImage: "stop.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    Task {
                        await vpn.connectVPN(sharedSecret: sharedSecretInput, password: passwordInput)
                        if let pid = store.activeProfileId {
                            store.logSecurityEvent(.vpnConfigured, accountId: pid, detail: vpn.config.vpnProtocol.rawValue)
                        }
                    }
                } label: {
                    Label("Connect / Apply Tunnel", systemImage: "bolt.shield.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var nerdRoutingAndOnDemandCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.l("Split-Tunneling, Leak Guards & On-Demand"), systemImage: "arrow.triangle.branch")
                .font(.headline.bold())

            Toggle("Kill Switch (Include All Networks)", isOn: $vpn.config.killSwitchEnabled)
                .tint(store.activeAccent.primary)
            Toggle("IPv6 Leak Guard", isOn: $vpn.config.ipv6LeakGuard)
                .tint(store.activeAccent.primary)
            Toggle("Allow Local LAN / AirPlay / Printers", isOn: $vpn.config.excludeLocalLAN)
                .tint(store.activeAccent.primary)

            Picker("On-Demand Rule", selection: $vpn.config.onDemandPolicy) {
                ForEach(VPNOnDemandPolicy.allCases) { policy in
                    Text(policy.rawValue).tag(policy)
                }
            }
            .pickerStyle(.menu)

            VStack(alignment: .leading, spacing: 4) {
                Text("Excluded Split-Tunnel CIDRs").font(.caption.bold()).foregroundStyle(.secondary)
                TextField("10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16", text: $vpn.config.splitTunnelExclusions)
                    .font(.system(.caption, design: .monospaced))
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Trusted Home Wi-Fi SSIDs (auto-bypass)").font(.caption.bold()).foregroundStyle(.secondary)
                TextField("Home-5G, Office-WiFi", text: $vpn.config.trustedSSIDs)
                    .font(.caption)
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var nerdConfigExportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Generated Profile Preview"), systemImage: "doc.plaintext.fill")
                    .font(.headline.bold())
                Spacer()
                Button {
                    H2Clipboard.copy(vpn.generatedConfigPreview(), expiresAfter: 120)
                    copiedConfigToast = true
                    H2Haptic.success()
                } label: {
                    Label(copiedConfigToast ? "Copied" : "Copy Config", systemImage: "doc.on.doc")
                        .font(.caption.bold())
                }
                .buttonStyle(.bordered)
            }

            Text(vpn.generatedConfigPreview())
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private var entitlementBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.l("Why iOS Blocked In-App Toggle (And How to Fix It)"))
                        .font(.subheadline.bold())
                        .foregroundStyle(.orange)
                    Text(store.l("1) Personal Xcode signing teams don't include Apple's paid Network Extension / Personal VPN entitlement. 2) You can STILL activate real system-wide Encrypted DNS (or IKEv2) right now by installing BUDget's Apple .mobileconfig profile below, or tap First-Time Setup."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                #if os(iOS)
                Button {
                    H2Haptic.tap()
                    Task { _ = await vpn.launchOneTapSafariProfileInstall() }
                } label: {
                    Label(store.l("1-Tap Safari Install"), systemImage: "safari.fill")
                        .font(.caption.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                #endif

                if let url = vpn.exportMobileConfigURL() {
                    ShareLink(item: url) {
                        Label(store.l("Share File"), systemImage: "square.and.arrow.up")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .tint(.green)
                }
                Button {
                    showingSetupGuide = true
                } label: {
                    Label(store.l("Guide"), systemImage: "book.fill")
                        .font(.caption.bold())
                }
                .buttonStyle(.bordered)
                .tint(.orange)
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - Interactive First-Time VPN & Encrypted DNS Setup Guide

struct VPNFirstTimeSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vpn = VPNShieldManager.shared
    @State private var step = 1

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Picker(store.l("Step"), selection: $step) {
                            Text(store.l("1. Why & Mode")).tag(1)
                            Text(store.l("2. Provider")).tag(2)
                            Text(store.l("3. Activate")).tag(3)
                        }
                        .pickerStyle(.segmented)

                        if step == 1 {
                            stepOneCard
                        } else if step == 2 {
                            stepTwoCard
                        } else {
                            stepThreeCard
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("First-Time VPN & DNS Setup"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Close")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(step < 3 ? store.l("Next") : store.l("Finish")) {
                        if step < 3 {
                            withAnimation(.snappy) { step += 1 }
                        } else {
                            vpn.config.hasCompletedSetupGuide = true
                            dismiss()
                        }
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var stepOneCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.l("Understanding BUDget VPN & Encrypted DNS"), systemImage: "shield.lefthalf.filled")
                .font(.headline.bold())
                .foregroundStyle(.cyan)
            Text(store.l("Apple requires two things for an in-app VPN button to flip ON inside an app: (1) a paid Apple Developer provisioning profile with Personal VPN / Network Extensions enabled, and (2) a real VPN server host + credentials. Without those, iOS blocks NEVPNManager."))
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider().opacity(0.4)

            Text(store.l("Pick how you want to protect your iPhone right now:"))
                .font(.subheadline.bold())

            ForEach(VPNProviderTemplate.allCases) { tpl in
                let selected = vpn.config.providerTemplate == tpl
                Button {
                    H2Haptic.tap()
                    vpn.config.providerTemplate = tpl
                    if tpl == .cloudflareDNS {
                        vpn.config.vpnProtocol = .dnsOnly
                    } else if tpl == .mullvad || tpl == .tailscale {
                        vpn.config.vpnProtocol = .wireguardProfile
                    } else {
                        vpn.config.vpnProtocol = .ikev2
                    }
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l(tpl.rawValue))
                                .font(.subheadline.bold())
                                .foregroundStyle(H2Theme.primaryText)
                            Text(store.l(tpl.setupSummary))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(selected ? Color.green.opacity(0.14) : H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var stepTwoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.l("Step 2: Pick Filter & Location"), systemImage: "globe")
                .font(.headline.bold())
                .foregroundStyle(store.activeAccent.inkHighlight)

            Picker(store.l("DNS Provider"), selection: $vpn.config.dnsProvider) {
                ForEach(DNSShieldProvider.allCases) { p in
                    Text(p.rawValue).tag(p)
                }
            }
            .pickerStyle(.menu)

            Picker(store.l("Location"), selection: $vpn.config.vpnRegion) {
                ForEach(VPNServerRegion.allCases) { region in
                    Text("\(region.flag) \(region.rawValue) (\(region.airportCode))").tag(region)
                }
            }
            .pickerStyle(.menu)

            if vpn.config.providerTemplate != .cloudflareDNS {
                Divider().opacity(0.4)
                Text(store.l("If using a full VPN (Proton Free, Windscribe, Mullvad, or your own server), enter your server hostname & username here:"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(store.l("Server Hostname (e.g. ca-tor.protonvpn.net)"), text: $vpn.config.customServerHost)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                TextField(store.l("Username / OpenVPN-IKEv2 User (optional)"), text: $vpn.config.vpnUsername)
                    .h2EmailKeyboard()
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var stepThreeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.l("Step 3: 1-Tap Install Profile & Verify"), systemImage: "checkmark.shield.fill")
                .font(.headline.bold())
                .foregroundStyle(.green)

            Text(store.l("1. Tap Install via Safari (1-Tap) below and tap Allow when iOS asks to download the configuration profile.\n2. Open iOS Settings → General → VPN & Device Management → BUDget Shield → Install.\n3. You can also save the .mobileconfig file manually if you prefer."))
                .font(.caption)
                .foregroundStyle(.secondary)

            #if os(iOS)
            Button {
                H2Haptic.tap()
                Task { _ = await vpn.launchOneTapSafariProfileInstall() }
            } label: {
                Label(store.l("Install DNS Profile in Safari (1-Tap)"), systemImage: "safari.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)

            Button {
                H2Haptic.tap()
                vpn.openIOSSettingsForProfile()
            } label: {
                Label(store.l("Open iOS Settings → VPN & Device Management"), systemImage: "gear")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.orange)
            #endif

            if let url = vpn.exportMobileConfigURL() {
                ShareLink(item: url) {
                    Label(store.l("Save / AirDrop .mobileconfig File"), systemImage: "arrow.down.doc.fill")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .tint(.green)
            }

            Button {
                Task { await vpn.probeAllEncryptedDNSProviders() }
            } label: {
                Label(vpn.isProbingLatency ? store.l("Testing Live DNS...") : store.l("Verify Live Encrypted DNS Speed"), systemImage: "bolt.horizontal.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.cyan)

            if let res = vpn.liveDNSVerificationResult {
                Text(res)
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }
}
