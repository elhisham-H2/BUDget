import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif
#if canImport(VisionKit) && os(iOS)
import VisionKit
#endif

enum PasswordImportFocus: String, Identifiable, CaseIterable {
    case autoAll = "Auto-Detect All"
    case applePasswords = "Apple Passwords"
    case microsoftAuthenticator = "Microsoft 2FA"
    case browsers = "Chrome / Edge / Brave"
    case passwordManagers = "1Password / Bitwarden"
    case wifiNetworks = "Wi-Fi & Routers"
    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .autoAll: return "Auto All"
        case .applePasswords: return "Apple Passwords"
        case .microsoftAuthenticator: return "Microsoft 2FA"
        case .browsers: return "Browsers"
        case .passwordManagers: return "1Password / Bit"
        case .wifiNetworks: return "Wi-Fi QR"
        }
    }

    var icon: String {
        switch self {
        case .autoAll: return "sparkles"
        case .applePasswords: return "key.fill"
        case .microsoftAuthenticator: return "qrcode.viewfinder"
        case .browsers: return "globe"
        case .passwordManagers: return "lock.rectangle.stack.fill"
        case .wifiNetworks: return "wifi"
        }
    }

    var tint: Color {
        switch self {
        case .autoAll: return .purple
        case .applePasswords: return .green
        case .microsoftAuthenticator: return .cyan
        case .browsers: return .blue
        case .passwordManagers: return .indigo
        case .wifiNetworks: return .teal
        }
    }
}

// MARK: - Password Vault Main View

struct PasswordVaultView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = PasswordVaultStore.shared

    var startWithCSVImport: Bool = false
    var initialImportFocus: PasswordImportFocus = .applePasswords

    enum SmartSection: String, CaseIterable, Identifiable {
        case all = "All"
        case passkeys = "Passkeys"
        case codes = "2FA Codes"
        case wifi = "Wi-Fi"
        case security = "Security"
        case deleted = "Deleted"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .all: return "tray.full.fill"
            case .passkeys: return "person.badge.key.fill"
            case .codes: return "lock.shield.fill"
            case .wifi: return "wifi"
            case .security: return "exclamationmark.shield.fill"
            case .deleted: return "trash.fill"
            }
        }
    }

    enum HealthFilter: String, CaseIterable, Identifiable {
        case none = "All Entries"
        case weak = "Weak"
        case reused = "Reused"
        case aged = "Aging"
        case missing2FA = "Needs 2FA"
        case breached = "Breached"
        var id: String { rawValue }
    }

    @State private var searchText = ""
    @State private var smartSection: SmartSection = .all
    @State private var selectedCategory: VaultCredentialCategory = .all
    @State private var healthFilter: HealthFilter = .none
    @State private var editingEntry: PasswordVaultEntry?
    @State private var viewingEntry: PasswordVaultEntry?
    @State private var showingGenerator = false
    @State private var showingImportSheet = false
    @State private var importFocus: PasswordImportFocus = .applePasswords
    @State private var showingExportSheet = false
    @State private var showingRecoveryKit = false
    @State private var showingVaultPINGateForImport = false
    @State private var showingVaultPINSetup = false
    @State private var isUnlocking = false
    @State private var gateError: String?
    @State private var copiedBanner: String?
    @AppStorage("h2_hibp_opt_in") private var hibpOptIn = false

    private var health: PasswordHealthSummary { vault.healthSummary }

    private var securityIssueIds: Set<UUID> {
        health.weakIds.union(health.reusedIds).union(health.agedIds).union(health.missing2FABankingIds).union(vault.breachedIds)
    }

    private var filteredEntries: [PasswordVaultEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = smartSection == .deleted ? vault.deletedEntries : vault.activeEntries

        return source.filter { entry in
            switch smartSection {
            case .all:
                if selectedCategory != .all && entry.category != selectedCategory { return false }
            case .passkeys:
                guard entry.itemKind == .passkey else { return false }
            case .codes:
                guard entry.hasTOTP || entry.itemKind == .totp else { return false }
            case .wifi:
                guard entry.itemKind == .wifi else { return false }
            case .security:
                guard securityIssueIds.contains(entry.id) else { return false }
            case .deleted:
                break
            }

            if smartSection != .deleted {
                switch healthFilter {
                case .none: break
                case .weak: if !health.weakIds.contains(entry.id) { return false }
                case .reused: if !health.reusedIds.contains(entry.id) { return false }
                case .aged: if !health.agedIds.contains(entry.id) { return false }
                case .missing2FA: if !health.missing2FABankingIds.contains(entry.id) { return false }
                case .breached: if !vault.breachedIds.contains(entry.id) { return false }
                }
            }

            guard !query.isEmpty else { return true }
            return entry.title.localizedCaseInsensitiveContains(query)
                || entry.username.localizedCaseInsensitiveContains(query)
                || entry.urlString.localizedCaseInsensitiveContains(query)
                || entry.wifiSSID.localizedCaseInsensitiveContains(query)
                || entry.sharedGroupName.localizedCaseInsensitiveContains(query)
                || entry.tags.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    private func count(for section: SmartSection) -> Int {
        switch section {
        case .all: return vault.activeEntries.count
        case .passkeys: return vault.activeEntries.filter { $0.itemKind == .passkey }.count
        case .codes: return vault.activeEntries.filter { $0.hasTOTP || $0.itemKind == .totp }.count
        case .wifi: return vault.activeEntries.filter { $0.itemKind == .wifi }.count
        case .security: return securityIssueIds.count
        case .deleted: return vault.deletedEntries.count
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                if vault.isUnlocked {
                    unlockedContent
                } else {
                    lockedContent
                }
            }
            .navigationTitle(store.l("Password Vault"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Done")) {
                        vault.lock()
                        dismiss()
                    }
                }
                if vault.isUnlocked {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            showingGenerator = true
                        } label: {
                            Image(systemName: "wand.and.stars")
                        }
                        .accessibilityLabel(store.l("Password Generator"))

                        Menu {
                            Button {
                                editingEntry = PasswordVaultEntry(title: "", username: "", password: PasswordVaultGenerator.generatePassword(), itemKind: .login)
                            } label: {
                                Label(store.l("New Login / Password"), systemImage: "key.fill")
                            }
                            Button {
                                editingEntry = PasswordVaultEntry(title: "", username: "", password: "", itemKind: .totp)
                            } label: {
                                Label(store.l("New 2FA Verification Code"), systemImage: "lock.shield.fill")
                            }
                            Button {
                                editingEntry = PasswordVaultEntry(title: "", username: "", password: "", itemKind: .wifi)
                            } label: {
                                Label(store.l("New Wi-Fi Network"), systemImage: "wifi")
                            }
                            Button {
                                editingEntry = PasswordVaultEntry(title: "", username: "", password: "", itemKind: .passkey)
                            } label: {
                                Label(store.l("New Passkey"), systemImage: "person.badge.key.fill")
                            }
                            Divider()
                            Button {
                                Task { await beginCSVImportFlow(focus: .autoAll) }
                            } label: {
                                Label(store.l("Auto-Detect / Choose App Import"), systemImage: "sparkles")
                            }
                            Button {
                                Task { await beginCSVImportFlow(focus: .applePasswords) }
                            } label: {
                                Label(store.l("Import from Apple Passwords"), systemImage: "key.fill")
                            }
                            Button {
                                Task { await beginCSVImportFlow(focus: .microsoftAuthenticator) }
                            } label: {
                                Label(store.l("Import 2FA (Microsoft Authenticator)"), systemImage: "qrcode.viewfinder")
                            }
                            Button {
                                Task { await beginCSVImportFlow(focus: .wifiNetworks) }
                            } label: {
                                Label(store.l("Import Wi-Fi QR & Passwords"), systemImage: "wifi")
                            }
                            Button {
                                showingExportSheet = true
                            } label: {
                                Label(store.l("Export (CSV or .h2vault)"), systemImage: "square.and.arrow.up")
                            }
                            Button {
                                showingVaultPINSetup = true
                            } label: {
                                Label(PINLock.vault.isSet ? store.l("Change Vault PIN") : store.l("Set Vault PIN"), systemImage: "lock.rotation")
                            }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                    }
                }
            }
            .task {
                importFocus = initialImportFocus
                vault.switchProfile(store.activeProfileId)
                if startWithCSVImport {
                    await beginCSVImportFlow(focus: initialImportFocus)
                } else if !vault.isUnlocked {
                    await triggerUnlock()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    PrivacyShieldController.shared.setVisible(false, reason: .vault)
                case .inactive:
                    if vault.isUnlocked {
                        PrivacyShieldController.shared.setVisible(true, reason: .vault)
                    }
                case .background:
                    if vault.isUnlocked {
                        PrivacyShieldController.shared.setVisible(true, reason: .vault)
                    }
                    vault.lock()
                @unknown default:
                    break
                }
            }
            .sheet(item: $editingEntry) { entry in
                PasswordVaultEditorSheet(entry: entry) { saved in
                    vault.addOrUpdate(saved)
                }
                .environmentObject(store)
            }
            .sheet(item: $viewingEntry) { entry in
                PasswordVaultDetailSheet(entry: entry, onCopy: showCopied, onEdit: { toEdit in
                    viewingEntry = nil
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        editingEntry = toEdit
                    }
                }, onDelete: {
                    vault.delete(id: entry.id)
                    viewingEntry = nil
                })
                .environmentObject(store)
            }
            .sheet(isPresented: $showingGenerator) {
                PasswordGeneratorSheet { generated in
                    H2Clipboard.copy(generated, expiresAfter: 90)
                    showCopied("Generated password")
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingVaultPINGateForImport) {
                VaultPINGateSheet(
                    title: "Import from Passwords CSV",
                    subtitle: "Face ID verified. Enter your Vault PIN to import local CSV credentials strictly in memory."
                ) {
                    vault.markUnlockedAfterDualAuth(profileId: store.activeProfileId)
                    showingImportSheet = true
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingVaultPINSetup) {
                PINSetupSheet(lock: .vault, title: "Vault PIN Setup") {
                    showCopied("Vault PIN")
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingImportSheet) {
                PasswordCSVImportSheet(initialFocus: importFocus) { focusImported in
                    if focusImported == .microsoftAuthenticator {
                        withAnimation(.snappy) { smartSection = .codes }
                    } else if focusImported == .wifiNetworks {
                        withAnimation(.snappy) { smartSection = .wifi }
                    }
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingExportSheet) {
                PasswordVaultExportSheet().environmentObject(store)
            }
            .sheet(isPresented: $showingRecoveryKit) {
                PasskeyRecoveryKitSheet().environmentObject(store)
            }
            .alert(store.l("Security Verification"), isPresented: Binding(get: { gateError != nil }, set: { if !$0 { gateError = nil } })) {
                Button(store.l("OK"), role: .cancel) { gateError = nil }
            } message: {
                Text(gateError ?? "")
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var lockedContent: some View {
        ScrollView {
            VStack(spacing: 18) {
                BuddyHero(
                    label: store.l("AES-256-GCM Encrypted"),
                    amount: store.l("Locked."),
                    note: store.l("Protected by Keychain hardware keys & \(NotificationAndSecurityService.biometryDisplayName()). Local only — never synced to cloud."),
                    place: .wallet
                )
                Button {
                    Task { await triggerUnlock() }
                } label: {
                    Label("Unlock with \(NotificationAndSecurityService.biometryDisplayName())", systemImage: NotificationAndSecurityService.biometrySystemImage())
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.obsidianBlack)
                        .frame(maxWidth: .infinity, minHeight: 62)
                        .background(H2Theme.primaryText, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(isUnlocking)

                Button {
                    Task { await beginCSVImportFlow(focus: .applePasswords) }
                } label: {
                    Label(store.l("Import from Apple Passwords"), systemImage: "key.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.green)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(H2Theme.obsidianElevated, in: .capsule)
                }
                .buttonStyle(.plain)

                Button {
                    Task { await beginCSVImportFlow(focus: .microsoftAuthenticator) }
                } label: {
                    Label(store.l("Import 2FA (Microsoft Authenticator)"), systemImage: "qrcode.viewfinder")
                        .font(.subheadline.bold())
                        .foregroundStyle(.cyan)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(H2Theme.obsidianElevated, in: .capsule)
                }
                .buttonStyle(.plain)

                if let error = vault.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            .padding()
        }
    }

    private var unlockedContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let copiedBanner {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text(copiedBanner).font(.caption.bold())
                        Spacer()
                        Text(store.l("Auto-clears from clipboard")).font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color.green.opacity(0.14), in: .rect(cornerRadius: 12))
                }

                quickActionsStrip
                importPasswordsBanner
                healthBanner

                // Apple Passwords-style quick grid tiles
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(SmartSection.allCases) { sec in
                        let selected = smartSection == sec
                        let tint: Color = switch sec {
                        case .all: store.activeAccent.inkHighlight
                        case .passkeys: .cyan
                        case .codes: .green
                        case .wifi: .blue
                        case .security: securityIssueIds.isEmpty ? .green : .orange
                        case .deleted: .gray
                        }
                        Button {
                            withAnimation(.snappy) {
                                smartSection = sec
                                if sec != .all { healthFilter = .none }
                            }
                            H2Haptic.tap()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: sec.icon)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(tint)
                                    Spacer()
                                    Text("\(count(for: sec))")
                                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                                        .foregroundStyle(H2Theme.primaryText)
                                }
                                Text(store.l(sec.rawValue))
                                    .font(.caption.bold())
                                    .foregroundStyle(selected ? .white : .secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .padding(11)
                            .background(selected ? tint.opacity(0.22) : H2Theme.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? tint.opacity(0.65) : H2Theme.subtleStroke, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if smartSection == .all {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(VaultCredentialCategory.allCases) { cat in
                                let selected = selectedCategory == cat
                                Button {
                                    selectedCategory = cat
                                } label: {
                                    Label(store.l(cat.rawValue), systemImage: cat.icon)
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                        .foregroundStyle(H2Theme.primaryText)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if smartSection == .deleted && !vault.deletedEntries.isEmpty {
                    HStack {
                        Text(store.l("Items are permanently removed after 30 days."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(store.l("Empty Trash"), role: .destructive) {
                            vault.emptyTrash()
                            H2Haptic.tap()
                        }
                        .font(.caption.bold())
                    }
                    .padding(.horizontal, 4)
                }

                if filteredEntries.isEmpty {
                    emptyVaultCard
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredEntries) { entry in
                            entryRow(entry)
                        }
                    }
                }
            }
            .padding()
        }
        .searchable(text: $searchText, prompt: store.l("Search logins, Wi-Fi, 2FA, tags"))
    }

    private var quickActionsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                quickActionPill(title: "New Login", icon: "plus.circle.fill", tint: store.activeAccent.inkHighlight) {
                    editingEntry = PasswordVaultEntry(title: "", username: "", password: PasswordVaultGenerator.generatePassword(), itemKind: .login)
                }
                quickActionPill(title: "Smart Import", icon: "sparkles", tint: .purple) {
                    Task { await beginCSVImportFlow(focus: .autoAll) }
                }
                quickActionPill(title: "Apple Passwords", icon: "key.fill", tint: .green) {
                    Task { await beginCSVImportFlow(focus: .applePasswords) }
                }
                quickActionPill(title: "Microsoft 2FA", icon: "qrcode.viewfinder", tint: .cyan) {
                    Task { await beginCSVImportFlow(focus: .microsoftAuthenticator) }
                }
                quickActionPill(title: "Wi-Fi QR", icon: "wifi", tint: .teal) {
                    Task { await beginCSVImportFlow(focus: .wifiNetworks) }
                }
                quickActionPill(title: "2FA Codes", icon: "lock.shield.fill", tint: .mint) {
                    withAnimation(.snappy) { smartSection = .codes }
                }
                quickActionPill(title: "Generator", icon: "wand.and.stars", tint: .indigo) {
                    showingGenerator = true
                }
                quickActionPill(title: "Recovery Kit", icon: "doc.text.magnifyingglass", tint: .blue) {
                    showingRecoveryKit = true
                }
                quickActionPill(title: PINLock.vault.isSet ? "Vault PIN ✓" : "Set Vault PIN", icon: "key.radiowaves.forward.fill", tint: .orange) {
                    showingVaultPINSetup = true
                }
            }
        }
    }

    private func quickActionPill(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            H2Haptic.tap()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(store.l(title))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(.caption.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(tint.opacity(0.16), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.38), lineWidth: 1))
            .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }

    private var importPasswordsBanner: some View {
        HStack(spacing: 10) {
            Button {
                Task { await beginCSVImportFlow(focus: .applePasswords) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "key.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.green)
                        .frame(width: 34, height: 34)
                        .background(Color.green.opacity(0.18), in: .rect(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Apple Passwords"))
                            .font(.caption.bold())
                            .foregroundStyle(H2Theme.primaryText)
                            .lineLimit(1)
                        Text(store.l("1-Tap CSV / Clipboard"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
            }
            .buttonStyle(.plain)

            Button {
                Task { await beginCSVImportFlow(focus: .microsoftAuthenticator) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.subheadline.bold())
                        .foregroundStyle(.cyan)
                        .frame(width: 34, height: 34)
                        .background(Color.cyan.opacity(0.18), in: .rect(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Microsoft 2FA"))
                            .font(.caption.bold())
                            .foregroundStyle(H2Theme.primaryText)
                            .lineLimit(1)
                        Text(store.l("QR · Photos · Setup Key"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
            }
            .buttonStyle(.plain)
        }
    }

    private var healthBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: Double(health.overallScore) / 100)
                        .stroke(health.overallScore >= 85 ? Color.green : (health.overallScore >= 60 ? Color.orange : Color.red),
                                style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(health.overallScore)")
                        .font(.system(.headline, design: .rounded, weight: .black))
                }
                .frame(width: 54, height: 54)

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Vault Security Health"))
                        .font(.headline.bold())
                    Text("\(vault.activeEntries.count) encrypted items • Keychain AES-256-GCM")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingGenerator = true
                } label: {
                    Label(store.l("Generate"), systemImage: "wand.and.stars")
                        .font(.caption.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
            }

            if !vault.activeEntries.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        healthPill(.none, count: vault.activeEntries.count, tint: store.activeAccent.inkHighlight)
                        healthPill(.weak, count: health.weakIds.count, tint: .red)
                        healthPill(.reused, count: health.reusedIds.count, tint: .orange)
                        healthPill(.aged, count: health.agedIds.count, tint: .yellow)
                        healthPill(.missing2FA, count: health.missing2FABankingIds.count, tint: .cyan)
                        if hibpOptIn || !vault.breachedIds.isEmpty {
                            healthPill(.breached, count: vault.breachedIds.count, tint: .pink)
                        }
                    }
                }
            }

            Divider().opacity(0.35)

            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: $hibpOptIn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Opt-In Breach Check (HIBP k-Anonymity)"))
                            .font(.caption.bold())
                        Text(store.l("Sends only the first 5 characters of each SHA-1 hash. Passwords never leave your device."))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(store.activeAccent.primary)

                if hibpOptIn {
                    HStack(spacing: 10) {
                        Button {
                            Task {
                                await vault.scanForBreachesOptIn()
                                H2Haptic.tap()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if vault.isScanningBreaches {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "checkmark.shield.fill")
                                }
                                Text(vault.isScanningBreaches ? store.l("Scanning…") : store.l("Scan Breaches Now"))
                            }
                            .font(.caption.bold())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.pink)
                        .disabled(vault.isScanningBreaches || vault.activeEntries.isEmpty)

                        Spacer()

                        if let scanDate = vault.breachScanDate {
                            Text(vault.breachedIds.isEmpty
                                 ? "\(store.l("0 breached")) · \(scanDate.formatted(date: .omitted, time: .shortened))"
                                 : "\(vault.breachedIds.count) \(store.l("breached"))")
                                .font(.caption2.bold())
                                .foregroundStyle(vault.breachedIds.isEmpty ? .green : .pink)
                        }
                    }
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func healthPill(_ filter: HealthFilter, count: Int, tint: Color) -> some View {
        let isSelected = healthFilter == filter
        return Button {
            healthFilter = isSelected ? .none : filter
        } label: {
            Text("\(store.l(filter.rawValue)) (\(count))")
                .font(.caption2.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? tint.opacity(0.32) : Color.white.opacity(0.06), in: Capsule())
                .overlay(Capsule().stroke(isSelected ? tint : .clear, lineWidth: 1))
                .foregroundStyle(isSelected ? .white : tint)
        }
        .buttonStyle(.plain)
    }

    private func entryRow(_ entry: PasswordVaultEntry) -> some View {
        let iconTintHex = entry.itemKind == .login ? entry.category.colorHex : entry.itemKind.colorHex
        let iconName = entry.itemKind == .login ? entry.category.icon : entry.itemKind.icon

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill((Color(hex: iconTintHex) ?? store.activeAccent.primary).opacity(0.22))
                        .frame(width: 44, height: 44)
                    Image(systemName: iconName)
                        .foregroundStyle(Color(hex: iconTintHex) ?? store.activeAccent.inkHighlight)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(entry.title).font(.headline).lineLimit(1)
                        if entry.isFavorite {
                            Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                        }
                        if entry.hasTOTP {
                            Text("2FA")
                                .font(.system(size: 10, weight: .black))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.22), in: Capsule())
                                .foregroundStyle(.green)
                        }
                        if !entry.sharedGroupName.isEmpty {
                            Text(entry.sharedGroupName)
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.22), in: Capsule())
                                .foregroundStyle(.cyan)
                        }
                        if !entry.isDeleted, vault.breachedIds.contains(entry.id) {
                            Text(store.l("BREACHED"))
                                .font(.system(size: 9, weight: .black))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.pink.opacity(0.24), in: Capsule())
                                .foregroundStyle(.pink)
                        }
                        if !entry.isDeleted, (health.weakIds.contains(entry.id) || health.reusedIds.contains(entry.id)) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    }
                    if entry.isDeleted {
                        Text("\(entry.daysUntilPermanentDeletion())d left before permanent deletion")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if entry.itemKind == .wifi {
                        Text("Wi-Fi · \(entry.wifiSSID.isEmpty ? entry.title : entry.wifiSSID)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else if entry.itemKind == .passkey {
                        Text("Passkey · \(entry.passkeyRelyingParty.isEmpty ? entry.domainLabel : entry.passkeyRelyingParty)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(entry.username.isEmpty ? entry.domainLabel : entry.username)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if entry.isDeleted {
                    Button {
                        vault.restore(id: entry.id)
                        H2Haptic.success()
                    } label: {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Restore")
                } else if entry.hasTOTP {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let rem = entry.totpSecondsRemaining(at: ctx.date)
                        let code = entry.liveTOTPCode(at: ctx.date) ?? "------"
                        Button {
                            H2Clipboard.copy(code, expiresAfter: 30)
                            showCopied("2FA Code \(code)")
                        } label: {
                            HStack(spacing: 6) {
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(code)
                                        .font(.system(.callout, design: .monospaced, weight: .black))
                                        .foregroundStyle(rem <= 5 ? .orange : .green)
                                    Text("\(rem)s")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)
                                }
                                Image(systemName: "doc.on.doc.fill")
                                    .font(.caption2)
                                    .foregroundStyle(rem <= 5 ? .orange : .green)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background((rem <= 5 ? Color.orange : Color.green).opacity(0.14), in: .rect(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke((rem <= 5 ? Color.orange : Color.green).opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !entry.isDeleted, (!entry.username.isEmpty || !entry.password.isEmpty) {
                HStack(spacing: 8) {
                    if !entry.username.isEmpty {
                        Button {
                            H2Clipboard.copy(entry.username, expiresAfter: 90)
                            showCopied("\(entry.title) user")
                        } label: {
                            Label(store.l("Copy User"), systemImage: "person.fill")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(H2Theme.obsidianElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if !entry.password.isEmpty {
                        Button {
                            H2Clipboard.copy(entry.password, expiresAfter: 90)
                            showCopied("\(entry.title) password")
                        } label: {
                            Label(store.l("Copy Password"), systemImage: "key.fill")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(H2Theme.obsidianElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
        .contentShape(Rectangle())
        .onTapGesture { viewingEntry = entry }
        .contextMenu {
            if entry.isDeleted {
                Button { vault.restore(id: entry.id) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }
                Button(role: .destructive) { vault.permanentlyDelete(id: entry.id) } label: { Label("Delete Forever", systemImage: "trash.slash") }
            } else {
                if !entry.username.isEmpty {
                    Button {
                        H2Clipboard.copy(entry.username, expiresAfter: 90)
                        showCopied("Username")
                    } label: { Label("Copy Username", systemImage: "person.fill") }
                }
                if !entry.password.isEmpty {
                    Button {
                        H2Clipboard.copy(entry.password, expiresAfter: 90)
                        showCopied("Password")
                    } label: { Label("Copy Password", systemImage: "key.fill") }
                }
                if entry.hasTOTP, let code = entry.liveTOTPCode() {
                    Button {
                        H2Clipboard.copy(code, expiresAfter: 30)
                        showCopied("2FA Code \(code)")
                    } label: { Label("Copy Live 2FA Code", systemImage: "clock.badge.checkmark") }
                }
                Button { vault.toggleFavorite(id: entry.id) } label: {
                    Label(entry.isFavorite ? "Unfavorite" : "Favorite", systemImage: entry.isFavorite ? "star.slash" : "star")
                }
                Divider()
                Button(role: .destructive) { vault.delete(id: entry.id) } label: {
                    Label("Move to Recently Deleted", systemImage: "trash")
                }
            }
        }
    }

    private var emptyVaultCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Zero-Knowledge Password Vault"))
                .h2Heading()
            Text(store.l("Save banking logins, 2FA authenticator secrets, API keys, and recovery notes. Encrypted on-device with AES-256-GCM."))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button {
                    Task { await beginCSVImportFlow(focus: .applePasswords) }
                } label: {
                    Label(store.l("Apple Passwords"), systemImage: "key.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Button {
                    Task { await beginCSVImportFlow(focus: .microsoftAuthenticator) }
                } label: {
                    Label(store.l("Microsoft 2FA"), systemImage: "qrcode.viewfinder")
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }

            Button {
                editingEntry = PasswordVaultEntry(title: "", username: "", password: PasswordVaultGenerator.generatePassword(), category: .banking)
            } label: {
                Label(store.l("Add Login Manually"), systemImage: "plus.circle.fill")
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func triggerUnlock() async {
        guard !isUnlocking else { return }
        isUnlocking = true
        defer { isUnlocking = false }
        let ok = await vault.unlock(profileId: store.activeProfileId)
        if ok, let profileId = store.activeProfileId {
            store.logSecurityEvent(.vaultUnlocked, accountId: profileId)
        }
    }

    private func beginCSVImportFlow(focus: PasswordImportFocus = .applePasswords) async {
        importFocus = focus
        if vault.isUnlocked {
            showingImportSheet = true
            return
        }
        let outcome = await NotificationAndSecurityService.authenticateDetailed(
            reason: store.l("Unlock Password Vault to import passwords and 2FA codes")
        )
        guard outcome.succeeded else {
            gateError = outcome.failureMessage ?? store.l("Face ID verification is required to unlock your vault.")
            return
        }
        if PINLock.vault.isSet {
            showingVaultPINGateForImport = true
        } else {
            vault.markUnlockedAfterDualAuth(profileId: store.activeProfileId)
            showingImportSheet = true
        }
    }

    private func showCopied(_ label: String) {
        H2Haptic.tap()
        copiedBanner = "\(label) copied"
        Task {
            try? await Task.sleep(for: .seconds(3))
            if copiedBanner == "\(label) copied" { copiedBanner = nil }
        }
    }
}

// MARK: - Detail Sheet (Live Offline CryptoKit TOTP + Reveal)

private struct PasswordVaultDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var store: AppDataStore
    let entry: PasswordVaultEntry
    var onCopy: (String) -> Void
    var onEdit: (PasswordVaultEntry) -> Void
    var onDelete: () -> Void

    @State private var revealPassword = false

    var body: some View {
        let headerIcon = entry.itemKind == .login ? entry.category.icon : entry.itemKind.icon
        let headerHex = entry.itemKind == .login ? entry.category.colorHex : entry.itemKind.colorHex

        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: headerIcon)
                            .font(.title2)
                            .foregroundStyle(Color(hex: headerHex) ?? store.activeAccent.inkHighlight)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.08), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title).font(.title3.bold())
                            Text(entry.itemKind == .login ? store.l(entry.category.rawValue) : store.l(entry.itemKind.rawValue))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !entry.urlString.isEmpty {
                        LabeledContent("Website", value: entry.domainLabel)
                    }
                    if !entry.sharedGroupName.isEmpty {
                        LabeledContent("Shared Group", value: entry.sharedGroupName)
                    }
                    if entry.itemKind == .passkey {
                        if !entry.passkeyRelyingParty.isEmpty {
                            LabeledContent("Relying Party", value: entry.passkeyRelyingParty)
                        }
                        if !entry.passkeyCredentialId.isEmpty {
                            LabeledContent("Credential ID", value: entry.passkeyCredentialId)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if entry.itemKind == .wifi {
                    Section("Wi-Fi Network & Scannable QR") {
                        LabeledContent("Network Name (SSID)", value: entry.wifiSSID.isEmpty ? entry.title : entry.wifiSSID)
                        LabeledContent("Security", value: entry.wifiSecurity)
                        if !entry.password.isEmpty {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Wi-Fi Password").font(.caption).foregroundStyle(.secondary)
                                    Text(revealPassword ? entry.password : String(repeating: "•", count: max(10, min(20, entry.password.count))))
                                        .font(.system(.body, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                                Spacer()
                                Button { revealPassword.toggle() } label: {
                                    Image(systemName: revealPassword ? "eye.slash.fill" : "eye.fill")
                                }
                                .padding(.trailing, 8)
                                Button {
                                    H2Clipboard.copy(entry.password, expiresAfter: 90)
                                    onCopy("Wi-Fi Password")
                                } label: { Image(systemName: "doc.on.doc") }
                            }
                        }
                        if let qrText = entry.wifiQRString, let cg = VaultBarcodeService.image(for: qrText, format: .qr) {
                            VStack(spacing: 8) {
                                Image(decorative: cg, scale: 1)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 180)
                                    .padding(10)
                                    .background(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                Text("Scan with Camera app to join Wi-Fi instantly")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Section("Credentials") {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Username / Email").font(.caption).foregroundStyle(.secondary)
                                Text(entry.username.isEmpty ? "—" : entry.username).textSelection(.enabled)
                            }
                            Spacer()
                            Button {
                                H2Clipboard.copy(entry.username, expiresAfter: 90)
                                onCopy("Username")
                            } label: { Image(systemName: "doc.on.doc") }
                            .disabled(entry.username.isEmpty)
                        }

                        if entry.itemKind != .passkey {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Password").font(.caption).foregroundStyle(.secondary)
                                    Text(revealPassword ? entry.password : String(repeating: "•", count: max(10, min(20, entry.password.count))))
                                        .font(.system(.body, design: .monospaced))
                                        .textSelection(.enabled)
                                }
                                Spacer()
                                Button { revealPassword.toggle() } label: {
                                    Image(systemName: revealPassword ? "eye.slash.fill" : "eye.fill")
                                }
                                .padding(.trailing, 8)
                                Button {
                                    H2Clipboard.copy(entry.password, expiresAfter: 90)
                                    onCopy("Password")
                                } label: { Image(systemName: "doc.on.doc") }
                            }

                            HStack {
                                Text("Strength")
                                Spacer()
                                Text("\(entry.strengthScore)% · \(Int(PasswordVaultHealth.estimatedEntropyBits(for: entry.password))) bits")
                                    .font(.caption.bold())
                                    .foregroundStyle(entry.isWeak ? .orange : .green)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                if entry.hasTOTP {
                    Section("2FA Authenticator Code (Offline)") {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            let period = entry.effectiveTOTPPeriod
                            let remaining = entry.totpSecondsRemaining(at: ctx.date)
                            let code = entry.liveTOTPCode(at: ctx.date) ?? "Invalid"
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(code)
                                        .font(.system(size: 30, weight: .black, design: .monospaced))
                                        .foregroundStyle(remaining <= 5 ? .orange : store.activeAccent.inkHighlight)
                                    Text("Offline CryptoKit HMAC-SHA1 · Refreshes in \(remaining)s")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                ZStack {
                                    Circle().stroke(.white.opacity(0.15), lineWidth: 4)
                                    Circle()
                                        .trim(from: 0, to: Double(remaining) / period)
                                        .stroke(remaining <= 5 ? Color.orange : store.activeAccent.inkHighlight,
                                                style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                    Text("\(remaining)").font(.caption2.bold())
                                }
                                .frame(width: 38, height: 38)

                                Button {
                                    H2Clipboard.copy(code, expiresAfter: 30)
                                    onCopy("2FA code")
                                } label: {
                                    Image(systemName: "doc.on.doc.fill")
                                }
                                .padding(.leading, 8)
                            }
                        }

                        if let otpURL = entry.otpauthURL {
                            Button {
                                openURL(otpURL)
                            } label: {
                                Label("Open in Apple Passwords", systemImage: "key.fill")
                                    .font(.subheadline.bold())
                            }
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                if !entry.recoveryCodes.isEmpty {
                    Section("Recovery Codes") {
                        Text(entry.recoveryCodes)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                        Button {
                            H2Clipboard.copy(entry.recoveryCodes, expiresAfter: 90)
                            onCopy("Recovery codes")
                        } label: {
                            Label("Copy Recovery Codes", systemImage: "doc.on.doc")
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                if !entry.notes.isEmpty || !entry.tags.isEmpty {
                    Section("Details & Tags") {
                        if !entry.tags.isEmpty {
                            Text("Tags: " + entry.tags.joined(separator: ", ")).font(.caption)
                        }
                        if !entry.notes.isEmpty {
                            Text(entry.notes).font(.subheadline)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section {
                    if entry.isDeleted {
                        Button("Restore from Trash") {
                            PasswordVaultStore.shared.restore(id: entry.id)
                            dismiss()
                        }
                        .foregroundStyle(.green)
                        Button("Delete Permanently", role: .destructive) {
                            PasswordVaultStore.shared.permanentlyDelete(id: entry.id)
                            dismiss()
                        }
                    } else {
                        Button("Move to Recently Deleted", role: .destructive) {
                            onDelete()
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(entry.title)
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if !entry.isDeleted {
                    ToolbarItem(placement: .primaryAction) { Button("Edit") { onEdit(entry) } }
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Add / Edit Sheet

private struct PasswordVaultEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State var entry: PasswordVaultEntry
    var onSave: (PasswordVaultEntry) -> Void

    @State private var tagsText = ""
    @State private var otpURI = ""
    @State private var otpStatus: String?
    @State private var showingGenerator = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Item Type") {
                    Picker("Type", selection: $entry.itemKind) {
                        ForEach(PasswordVaultItemKind.allCases) { kind in
                            Label(store.l(kind.rawValue), systemImage: kind.icon).tag(kind)
                        }
                    }
                    TextField("Title (e.g. Scotiabank, Home Wi-Fi, GitHub)", text: $entry.title)
                    if entry.itemKind == .login {
                        Picker("Category", selection: $entry.category) {
                            ForEach(VaultCredentialCategory.editableCases) { cat in
                                Label(store.l(cat.rawValue), systemImage: cat.icon).tag(cat)
                            }
                        }
                    }
                    Toggle("Pin as Favorite", isOn: $entry.isFavorite).tint(store.activeAccent.primary)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if entry.itemKind == .wifi {
                    Section("Wi-Fi Details") {
                        TextField("Network Name (SSID)", text: $entry.wifiSSID)
                            .autocorrectionDisabled(true)
                        Picker("Security", selection: $entry.wifiSecurity) {
                            Text("WPA2/WPA3").tag("WPA2/WPA3")
                            Text("WPA2").tag("WPA2")
                            Text("WEP").tag("WEP")
                            Text("Open").tag("Open")
                        }
                        HStack {
                            TextField("Wi-Fi Password", text: $entry.password)
                                .font(.system(.body, design: .monospaced))
                                .autocorrectionDisabled(true)
                            Button { showingGenerator = true } label: {
                                Image(systemName: "wand.and.stars").foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Section("Credentials & Passkey") {
                        TextField("Website URL", text: $entry.urlString)
                            .h2EmailKeyboard()
                        TextField("Username or Email", text: $entry.username)
                            .h2EmailKeyboard()
                        if entry.itemKind == .passkey {
                            TextField("Relying Party (e.g. apple.com)", text: $entry.passkeyRelyingParty)
                                .h2EmailKeyboard()
                            TextField("Credential ID (optional)", text: $entry.passkeyCredentialId)
                                .font(.system(.caption, design: .monospaced))
                                .autocorrectionDisabled(true)
                        } else {
                            HStack {
                                TextField("Password", text: $entry.password)
                                    .font(.system(.body, design: .monospaced))
                                    .autocorrectionDisabled(true)
                                Button {
                                    showingGenerator = true
                                } label: {
                                    Image(systemName: "wand.and.stars").foregroundStyle(store.activeAccent.inkHighlight)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)

                    Section("2FA Verification Code (Optional)") {
                        TextField("Paste otpauth:// link or 2FA setup key", text: $otpURI)
                            .font(.system(.caption, design: .monospaced))
                            .autocorrectionDisabled(true)
                            .onChange(of: otpURI) { _, newValue in
                                if let parsed = PasswordVaultEntry.parseOtpauthDetailed(newValue) {
                                    entry.totpSecret = parsed.secret
                                    entry.totpDigits = parsed.digits
                                    entry.totpPeriod = parsed.period
                                    if entry.title.isEmpty, let t = parsed.title { entry.title = t }
                                    if entry.username.isEmpty, let u = parsed.username { entry.username = u }
                                    otpStatus = "Parsed 2FA secret cleanly!"
                                } else if let firstMig = PasswordVaultEntry.parseOtpauthMigration(newValue).first {
                                    entry.totpSecret = firstMig.totpSecret
                                    entry.totpDigits = firstMig.totpDigits
                                    entry.totpPeriod = firstMig.totpPeriod
                                    if entry.title.isEmpty { entry.title = firstMig.title }
                                    if entry.username.isEmpty { entry.username = firstMig.username }
                                    otpStatus = "Parsed migration 2FA secret cleanly!"
                                } else if let single = PasswordVaultEntry.parseStandaloneSecret(newValue) {
                                    entry.totpSecret = single.totpSecret
                                    otpStatus = "Valid Base32 2FA setup key!"
                                }
                            }
                        if let otpStatus {
                            Text(otpStatus).font(.caption).foregroundStyle(.green)
                        }
                        TextField("2FA TOTP Base32 Secret", text: $entry.totpSecret)
                            .font(.system(.caption, design: .monospaced))
                            .autocorrectionDisabled(true)
                        TextField("Recovery backup codes (optional)", text: $entry.recoveryCodes, axis: .vertical)
                            .font(.system(.caption, design: .monospaced))
                            .lineLimit(2...4)
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section("Shared Group, Tags & Notes") {
                    TextField("Shared Group (e.g. Family, Household)", text: $entry.sharedGroupName)
                    TextField("Tags (comma separated)", text: $tagsText)
                    TextField("Recovery questions or notes", text: $entry.notes, axis: .vertical)
                        .lineLimit(3...6)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(entry.title.isEmpty ? "New Vault Item" : "Edit Vault Item")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        if entry.itemKind == .wifi, entry.wifiSSID.isEmpty { entry.wifiSSID = entry.title }
                        onSave(entry)
                        dismiss()
                    }
                    .disabled(entry.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                tagsText = entry.tags.joined(separator: ", ")
            }
            .sheet(isPresented: $showingGenerator) {
                PasswordGeneratorSheet { generated in
                    entry.password = generated
                }
                .environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Password & Passphrase Generator Sheet

struct PasswordGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var onUse: (String) -> Void

    @State private var usePassphrase = false
    @State private var length = 20.0
    @State private var includeUppercase = true
    @State private var includeLowercase = true
    @State private var includeNumbers = true
    @State private var includeSymbols = true
    @State private var wordCount = 4
    @State private var separator = "-"
    @State private var generated = ""

    private var bits: Int { Int(PasswordVaultHealth.estimatedEntropyBits(for: generated).rounded()) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $usePassphrase) {
                        Text("Random Password").tag(false)
                        Text("Memorable Passphrase").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: usePassphrase) { _, _ in regenerate() }

                    Text(generated)
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                        .textSelection(.enabled)
                        .padding(.vertical, 6)

                    HStack {
                        Text("Strength: \(PasswordVaultHealth.strengthScore(for: generated))% (\(bits) bits entropy)")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                        Spacer()
                        Button {
                            regenerate()
                        } label: {
                            Label("Regenerate", systemImage: "arrow.clockwise")
                                .font(.caption.bold())
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if usePassphrase {
                    Section("Passphrase Options") {
                        Stepper("Words: \(wordCount)", value: $wordCount, in: 3...8)
                            .onChange(of: wordCount) { _, _ in regenerate() }
                        Picker("Separator", selection: $separator) {
                            Text("Dash (-)").tag("-")
                            Text("Dot (.)").tag(".")
                            Text("Underscore (_)").tag("_")
                        }
                        .onChange(of: separator) { _, _ in regenerate() }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Section("Character Options") {
                        VStack(alignment: .leading) {
                            Text("Length: \(Int(length))")
                            Slider(value: $length, in: 8...64, step: 1) { _ in regenerate() }
                        }
                        Toggle("Uppercase (A–Z)", isOn: $includeUppercase).onChange(of: includeUppercase) { _, _ in regenerate() }
                        Toggle("Lowercase (a–z)", isOn: $includeLowercase).onChange(of: includeLowercase) { _, _ in regenerate() }
                        Toggle("Numbers (2–9)", isOn: $includeNumbers).onChange(of: includeNumbers) { _, _ in regenerate() }
                        Toggle("Symbols (!@#…)", isOn: $includeSymbols).onChange(of: includeSymbols) { _, _ in regenerate() }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section {
                    Button {
                        onUse(generated)
                        dismiss()
                    } label: {
                        Text("Use & Copy (90s Clipboard)")
                            .font(.headline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Password Generator")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear {
                if generated.isEmpty { regenerate() }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func regenerate() {
        if usePassphrase {
            generated = PasswordVaultGenerator.generatePassphrase(wordCount: wordCount, separator: separator)
        } else {
            generated = PasswordVaultGenerator.generatePassword(
                length: Int(length),
                uppercase: includeUppercase,
                lowercase: includeLowercase,
                numbers: includeNumbers,
                symbols: includeSymbols
            )
        }
    }
}

// MARK: - Easy Multi-App Password, 2FA & Wi-Fi Import Sheet

struct PasswordCSVImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    var initialFocus: PasswordImportFocus = .applePasswords
    var onImported: (PasswordImportFocus) -> Void = { _ in }

    enum PreviewKindFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case logins = "Logins"
        case totp = "2FA"
        case wifi = "Wi-Fi"
        var id: String { rawValue }
    }

    @State private var activeFocus: PasswordImportFocus = .applePasswords
    @State private var rawInputText = ""
    @State private var status: String?
    @State private var error: String?
    @State private var showingCSVImporter = false
    @State private var showingAuthenticatorFileImporter = false
    @State private var showingEncryptedImporter = false
    @State private var showingCameraQRScanner = false
    @State private var qrPhotoPick: PhotosPickerItem?
    @State private var isReadingQRPhoto = false
    @State private var showingManualPaste = false
    @State private var favoriteImported = true
    @State private var autoImportAutomatically = false

    // Interactive selective import state
    @State private var previewEntries: [PasswordVaultEntry] = []
    @State private var selectedPreviewIDs: Set<UUID> = []
    @State private var previewKindFilter: PreviewKindFilter = .all

    // Inline quick-label helper when user pastes/types a raw Base32 Microsoft setup key
    @State private var pendingRawSecret: String?
    @State private var rawSecretIssuer = "Microsoft 365"
    @State private var rawSecretAccount = ""

    @State private var encryptedBackupData: Data?
    @State private var encryptedPassword = ""
    @State private var pendingCSVURLToDelete: URL?
    @State private var pendingSummary: PasswordCSVImportSummary?
    @State private var deleteFeedback: String?
    @State private var recentlyImportedTOTPs: [PasswordVaultEntry] = []

    private var livePreview: PasswordImportPreview? {
        let trimmed = rawInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let base = PasswordVaultStore.shared.previewImport(trimmed)
        guard base.parsedTotal > 0 else { return nil }
        let activeEntries = previewEntries.count == base.entries.count ? previewEntries : base.entries
        return PasswordImportPreview(
            entries: activeEntries,
            parsedTotal: activeEntries.count,
            loginCount: base.loginCount,
            totpCount: base.totpCount,
            wifiCount: base.wifiCount,
            duplicateCount: base.duplicateCount,
            sourceLabel: base.sourceLabel
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    securityBadge
                    appSourceSelectorStrip
                    importModeBar

                    if let status {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text(status).font(.caption.bold()).foregroundStyle(H2Theme.primaryText)
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.green.opacity(0.16), in: .rect(cornerRadius: 12))
                    }
                    if let deleteFeedback {
                        Text(deleteFeedback)
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 4)
                    }
                    if let error {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                            Text(error).font(.caption.bold()).foregroundStyle(.red)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.14), in: .rect(cornerRadius: 12))
                    }

                    activeSourceCard

                    if let rawSecret = pendingRawSecret {
                        rawSecretLabelCard(secret: rawSecret)
                    }

                    if let preview = livePreview {
                        detectedPreviewCard(preview)
                    }

                    if !recentlyImportedTOTPs.isEmpty {
                        importedLiveCodesCard
                    }

                    advancedAndBackupCard
                }
                .padding()
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l(activeFocus.rawValue))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .onAppear {
                activeFocus = initialFocus
            }
            .onChange(of: qrPhotoPick) { _, pick in
                guard let pick else { return }
                Task { await handleQRPhotoPick(pick) }
            }
            #if canImport(VisionKit) && os(iOS)
            .sheet(isPresented: $showingCameraQRScanner) {
                NavigationStack {
                    LiveBarcodeScannerView { scannedValue, _ in
                        showingCameraQRScanner = false
                        Task { @MainActor in
                            processScannedOrPastedPayload(scannedValue, source: "QR Camera")
                        }
                    }
                    .ignoresSafeArea()
                    .navigationTitle(store.l(activeFocus == .wifiNetworks ? "Scan Wi-Fi QR Code" : "Scan 2FA / Wi-Fi QR Code"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(store.l("Cancel")) { showingCameraQRScanner = false }
                        }
                    }
                }
            }
            #endif
            .fileImporter(
                isPresented: $showingCSVImporter,
                allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText, .json]
            ) { result in
                handleImportedFileResult(result, offerDeleteAfterImport: true)
            }
            .fileImporter(
                isPresented: $showingAuthenticatorFileImporter,
                allowedContentTypes: [.commaSeparatedText, .json, .plainText, .tabSeparatedText]
            ) { result in
                handleImportedFileResult(result, offerDeleteAfterImport: true)
            }
            .fileImporter(isPresented: $showingEncryptedImporter, allowedContentTypes: [.data, .json]) { result in
                if case .success(let url) = result {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        encryptedBackupData = data
                        encryptedPassword = ""
                    }
                }
            }
            .alert(
                store.l("Delete Source Export File?"),
                isPresented: Binding(get: { pendingCSVURLToDelete != nil }, set: { if !$0 { pendingCSVURLToDelete = nil } })
            ) {
                Button(store.l("Delete File Now"), role: .destructive) {
                    if let url = pendingCSVURLToDelete {
                        pendingCSVURLToDelete = nil
                        deleteSourceCSVFile(at: url)
                    }
                }
                Button(store.l("Keep File"), role: .cancel) {
                    pendingCSVURLToDelete = nil
                    deleteFeedback = store.l("Remember to permanently delete the unencrypted export file in the Files app.")
                }
            } message: {
                let added = pendingSummary?.added ?? 0
                let otp = pendingSummary?.withTOTPCount ?? 0
                let wifi = pendingSummary?.wifiCount ?? 0
                Text(store.l("Imported \(added) items (\(otp) live 2FA, \(wifi) Wi-Fi) into local Keychain storage. Delete the unencrypted export file from storage now to stay safe."))
            }
            .alert(store.l("Decrypt Vault Backup"), isPresented: Binding(get: { encryptedBackupData != nil }, set: { if !$0 { encryptedBackupData = nil } })) {
                SecureField(store.l("Backup password"), text: $encryptedPassword)
                Button(store.l("Cancel"), role: .cancel) { encryptedBackupData = nil }
                Button(store.l("Import")) {
                    guard let data = encryptedBackupData else { return }
                    encryptedBackupData = nil
                    do {
                        let count = try PasswordVaultStore.shared.importEncryptedVault(data: data, password: encryptedPassword)
                        status = "Restored \(count) encrypted items."
                        error = nil
                    } catch {
                        self.error = error.localizedDescription
                        status = nil
                    }
                    encryptedPassword = ""
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    // MARK: - Subviews

    private var securityBadge: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.shield.fill")
                .font(.title3)
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.l("100% On-Device Encrypted Import"))
                    .font(.subheadline.bold())
                    .foregroundStyle(H2Theme.primaryText)
                Text(store.l("Parsed in memory only · Sealed with AES-256-GCM in your iPhone Keychain · Never leaves device"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
    }

    private var appSourceSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(PasswordImportFocus.allCases) { focus in
                    let selected = activeFocus == focus
                    Button {
                        H2Haptic.tap()
                        withAnimation(.snappy) { activeFocus = focus }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: focus.icon)
                                .font(.caption.bold())
                            Text(store.l(focus.shortLabel))
                                .font(.caption.bold())
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(selected ? focus.tint.opacity(0.28) : H2Theme.obsidianElevated, in: Capsule())
                        .overlay(Capsule().stroke(selected ? focus.tint : H2Theme.subtleStroke, lineWidth: 1))
                        .foregroundStyle(selected ? .white : H2Theme.primaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var importModeBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    H2Haptic.tap()
                    pasteFromClipboardIntoPreview()
                } label: {
                    Label(store.l("Auto-Detect Clipboard"), systemImage: "wand.and.stars")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                        .overlay(Capsule().stroke(store.activeAccent.primary.opacity(0.5), lineWidth: 1))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)

                Spacer()

                Picker(store.l("Import Behavior"), selection: $autoImportAutomatically) {
                    Text(store.l("Choose Items")).tag(false)
                    Text(store.l("Auto-Import")).tag(true)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 200)
            }
            Text(autoImportAutomatically
                 ? store.l("Auto-Import ON: Detected logins, 2FA, and Wi-Fi save automatically after scanning or picking a file.")
                 : store.l("Choose Items ON: Preview every item first and select specific logins, 2FA codes, or Wi-Fi networks."))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
    }

    @ViewBuilder
    private var activeSourceCard: some View {
        switch activeFocus {
        case .autoAll:
            universalAutoImportCard
        case .applePasswords:
            applePasswordsImportCard
        case .microsoftAuthenticator:
            microsoft2FAImportCard
        case .browsers:
            browserImportCard
        case .passwordManagers:
            passwordManagerImportCard
        case .wifiNetworks:
            wifiImportCard
        }
    }

    private var universalAutoImportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(.purple)
                Text(store.l("Universal Smart Auto-Detect"))
                    .font(.headline.bold())
                    .foregroundStyle(H2Theme.primaryText)
            }
            Text(store.l("Automatically detects Apple Passwords, Chrome, Edge, 1Password, Bitwarden, Microsoft Authenticator 2FA, and Wi-Fi QR codes or router text."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    H2Haptic.tap()
                    showingAuthenticatorFileImporter = true
                } label: {
                    Label(store.l("Pick Any File"), systemImage: "doc.badge.plus")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)

                Button {
                    H2Haptic.tap()
                    pasteFromClipboardIntoPreview()
                } label: {
                    Label(store.l("Clipboard Scan"), systemImage: "doc.on.clipboard.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }

            qrAndPhotoButtonsRow(cameraLabel: "Scan 2FA / Wi-Fi QR", photoLabel: "Photo QR Screenshot", tint: .purple)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private var browserImportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "globe")
                    .font(.headline)
                    .foregroundStyle(.blue)
                Text(store.l("Chrome, Edge, Brave & Firefox"))
                    .font(.headline.bold())
                    .foregroundStyle(H2Theme.primaryText)
            }
            Text(store.l("In Chrome/Edge Settings → Password Manager → Export Passwords (.csv), then pick the file or paste below to choose which logins to keep."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    H2Haptic.tap()
                    showingCSVImporter = true
                } label: {
                    Label(store.l("Pick Browser CSV"), systemImage: "tablecells.badge.ellipsis")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)

                Button {
                    H2Haptic.tap()
                    pasteFromClipboardIntoPreview()
                } label: {
                    Label(store.l("Paste CSV Text"), systemImage: "doc.on.clipboard.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private var passwordManagerImportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "lock.rectangle.stack.fill")
                    .font(.headline)
                    .foregroundStyle(.indigo)
                Text(store.l("1Password, Bitwarden, 2FAS & Aegis"))
                    .font(.headline.bold())
                    .foregroundStyle(H2Theme.primaryText)
            }
            Text(store.l("Supports CSV & JSON exports including nested logins, TOTP secrets, URLs, notes, and Wi-Fi fields."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    H2Haptic.tap()
                    showingAuthenticatorFileImporter = true
                } label: {
                    Label(store.l("Pick CSV / JSON"), systemImage: "doc.text.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)

                Button {
                    H2Haptic.tap()
                    showingEncryptedImporter = true
                } label: {
                    Label(store.l("Restore .h2vault"), systemImage: "lock.doc.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private var wifiImportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "wifi")
                    .font(.headline)
                    .foregroundStyle(.teal)
                Text(store.l("Import Wi-Fi Networks & Router Info"))
                    .font(.headline.bold())
                    .foregroundStyle(H2Theme.primaryText)
            }
            Text(store.l("Scan a router or iPhone Wi-Fi Share QR code, pick a Wi-Fi QR screenshot from Photos, paste router details (SSID / Password), or import a Wi-Fi CSV/JSON list."))
                .font(.caption)
                .foregroundStyle(.secondary)

            qrAndPhotoButtonsRow(cameraLabel: "Scan Wi-Fi QR (Camera)", photoLabel: "Wi-Fi QR from Photos", tint: .teal)

            HStack(spacing: 10) {
                Button {
                    H2Haptic.tap()
                    pasteFromClipboardIntoPreview()
                } label: {
                    Label(store.l("Paste Wi-Fi Text"), systemImage: "doc.on.clipboard.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)

                Button {
                    H2Haptic.tap()
                    showingAuthenticatorFileImporter = true
                } label: {
                    Label(store.l("Wi-Fi CSV / JSON"), systemImage: "tablecells.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    @ViewBuilder
    private func qrAndPhotoButtonsRow(cameraLabel: String, photoLabel: String, tint: Color) -> some View {
        let resolvedPhotoLabel = store.l(photoLabel)
        VStack(spacing: 8) {
            #if canImport(VisionKit) && os(iOS)
            Button {
                H2Haptic.tap()
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    showingCameraQRScanner = true
                } else {
                    error = store.l("Live camera scanner is unavailable on this device — use Import QR Screenshot from Photos or Paste below.")
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "qrcode.viewfinder").font(.title3.bold())
                    Text(store.l(cameraLabel)).font(.subheadline.bold())
                    Spacer()
                    Image(systemName: "camera.fill").font(.caption.bold())
                }
                .foregroundStyle(.white)
                .padding(12)
                .background(tint, in: .rect(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.h2Press)
            #endif

            PhotosPicker(selection: $qrPhotoPick, matching: .images) {
                HStack(spacing: 10) {
                    if isReadingQRPhoto {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "photo.badge.checkmark.fill").foregroundStyle(tint)
                    }
                    Text(resolvedPhotoLabel)
                        .font(.subheadline.bold())
                        .foregroundStyle(H2Theme.primaryText)
                    Spacer()
                }
                .padding(12)
                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.42), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var applePasswordsImportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                Text(store.l("Import from Apple Passwords"))
                    .font(.headline.bold())
                    .foregroundStyle(H2Theme.primaryText)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(store.l("Quick 2-Step Guide:"))
                    .font(.caption.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Text(store.l("1. Open Apple Passwords → tap ⋯ (or File on Mac) → Export All Passwords."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.l("2. Save CSV to Files, or tap Share → BUDget, or copy and tap a button below."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: .rect(cornerRadius: 10))

            Button {
                H2Haptic.tap()
                showingCSVImporter = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.badge.plus")
                        .font(.title3.bold())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.l("Pick Apple Passwords CSV File"))
                            .font(.subheadline.bold())
                        Text(store.l("Choose all or individual logins & 2FA codes to import"))
                            .font(.caption2)
                            .opacity(0.88)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(
                    LinearGradient(colors: [.green, .teal], startPoint: .leading, endPoint: .trailing),
                    in: .rect(cornerRadius: 14, style: .continuous)
                )
            }
            .buttonStyle(.h2Press)

            Button {
                H2Haptic.tap()
                pasteFromClipboardIntoPreview()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.on.clipboard.fill")
                        .font(.title3.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.l("Paste from Clipboard"))
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Text(store.l("Detects Apple Passwords, Chrome, Edge, 1Password, Bitwarden, or Wi-Fi text"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(13)
                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(H2Theme.subtleStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private var microsoft2FAImportCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.headline)
                    .foregroundStyle(.cyan)
                Text(store.l("Import 2FA from Microsoft Authenticator"))
                    .font(.headline.bold())
                    .foregroundStyle(H2Theme.primaryText)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(store.l("Fastest Ways to Bring Microsoft & Authenticator 2FA:"))
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Text(store.l("• Screenshot any 2FA setup QR (from Microsoft Security Info or another authenticator) and pick it from Photos."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.l("• Or scan a QR code with your Camera, paste a Setup Key / otpauth:// link, or import CSV/JSON."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: .rect(cornerRadius: 10))

            qrAndPhotoButtonsRow(cameraLabel: "Scan 2FA QR Code (Camera)", photoLabel: "Import QR Screenshot from Photos", tint: .cyan)

            HStack(spacing: 10) {
                Button {
                    H2Haptic.tap()
                    pasteFromClipboardIntoPreview()
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(store.l("Paste Key / Link"), systemImage: "doc.on.clipboard.fill")
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text(store.l("Setup key or otpauth://"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(11)
                    .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(H2Theme.subtleStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    H2Haptic.tap()
                    showingAuthenticatorFileImporter = true
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(store.l("Pick CSV / JSON"), systemImage: "doc.text.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                        Text(store.l("Edge · CSV · JSON · TXT"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(11)
                    .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(H2Theme.subtleStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func rawSecretLabelCard(secret: String) -> some View {
        let presets = ["Microsoft 365", "Google", "GitHub", "Apple", "Bank", "Discord"]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Name Your 2FA Verification Code"), systemImage: "tag.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.cyan)
                Spacer()
                Button(store.l("Cancel")) { pendingRawSecret = nil }
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { label in
                        Button {
                            rawSecretIssuer = label
                        } label: {
                            Text(label)
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(rawSecretIssuer == label ? Color.cyan.opacity(0.28) : H2Theme.obsidianSurface, in: Capsule())
                                .overlay(Capsule().stroke(rawSecretIssuer == label ? Color.cyan : H2Theme.subtleStroke, lineWidth: 1))
                                .foregroundStyle(rawSecretIssuer == label ? .white : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            TextField(store.l("Service Name (e.g. Microsoft 365, Work)"), text: $rawSecretIssuer)
                .padding(10)
                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))
            TextField(store.l("Account / Email (optional)"), text: $rawSecretAccount)
                .h2EmailKeyboard()
                .padding(10)
                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))

            Button {
                let title = rawSecretIssuer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Microsoft 365" : rawSecretIssuer.trimmingCharacters(in: .whitespacesAndNewlines)
                let newEntry = PasswordVaultEntry(
                    title: title,
                    username: rawSecretAccount.trimmingCharacters(in: .whitespacesAndNewlines),
                    password: "",
                    totpSecret: secret,
                    category: PasswordVaultEntry.inferredCategory(title: title),
                    isFavorite: favoriteImported,
                    itemKind: .totp
                )
                PasswordVaultStore.shared.addOrUpdate(newEntry)
                recentlyImportedTOTPs = [newEntry] + recentlyImportedTOTPs.prefix(4)
                status = store.l("Saved live 2FA code for \(title).")
                error = nil
                pendingRawSecret = nil
                rawInputText = ""
                previewEntries = []
                selectedPreviewIDs = []
                onImported(.microsoftAuthenticator)
                H2Haptic.success()
            } label: {
                Label(store.l("Save Live 2FA Code"), systemImage: "checkmark.circle.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func detectedPreviewCard(_ preview: PasswordImportPreview) -> some View {
        let existing = PasswordVaultStore.shared.entries
        let nonDuplicateEntries = preview.entries.filter { !PasswordVaultStore.isDuplicateCandidate($0, existing: existing) }
        let filteredEntries = preview.entries.filter { entry in
            switch previewKindFilter {
            case .all: return true
            case .logins: return entry.itemKind == .login || (!entry.password.isEmpty && entry.itemKind != .wifi)
            case .totp: return entry.hasTOTP || entry.itemKind == .totp
            case .wifi: return entry.itemKind == .wifi
            }
        }
        let chosenEntries = nonDuplicateEntries.filter { selectedPreviewIDs.contains($0.id) }
        let readyCount = max(0, preview.parsedTotal - preview.duplicateCount)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(preview.sourceLabel, systemImage: "sparkles")
                    .font(.subheadline.bold())
                    .foregroundStyle(.green)
                Spacer()
                Text("\(chosenEntries.count)/\(readyCount) selected")
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.2), in: Capsule())
                    .foregroundStyle(.green)
            }

            Text(store.l("Detected \(preview.loginCount) logins, \(preview.totpCount) live 2FA, \(preview.wifiCount) Wi-Fi (\(preview.duplicateCount) already in vault)."))
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PreviewKindFilter.allCases) { f in
                        let on = previewKindFilter == f
                        Button {
                            previewKindFilter = f
                        } label: {
                            Text(store.l(f.rawValue))
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(on ? store.activeAccent.primary : H2Theme.obsidianSurface, in: Capsule())
                                .foregroundStyle(on ? .white : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 6)
                    Button {
                        let allNewIDs = Set(nonDuplicateEntries.map(\.id))
                        if selectedPreviewIDs == allNewIDs {
                            selectedPreviewIDs.removeAll()
                        } else {
                            selectedPreviewIDs = allNewIDs
                        }
                    } label: {
                        Text(selectedPreviewIDs.count == nonDuplicateEntries.count && !nonDuplicateEntries.isEmpty
                             ? store.l("Deselect All")
                             : store.l("Select All New"))
                            .font(.caption2.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.cyan.opacity(0.18), in: Capsule())
                            .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)
                }
            }

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(filteredEntries) { entry in
                        let isDup = PasswordVaultStore.isDuplicateCandidate(entry, existing: existing)
                        let isChecked = !isDup && selectedPreviewIDs.contains(entry.id)
                        previewChecklistRow(entry: entry, isDup: isDup, isChecked: isChecked)
                    }
                }
            }
            .frame(maxHeight: 240)

            Toggle(store.l("Star newly imported items as Favorites"), isOn: $favoriteImported)
                .font(.caption.bold())
                .tint(store.activeAccent.primary)

            Button {
                let toImport = chosenEntries.isEmpty && readyCount == 0 ? preview.entries : chosenEntries
                let summary = PasswordVaultStore.shared.importSelectedEntries(toImport, favoriteImported: favoriteImported)
                if summary.added > 0 {
                    captureRecentlyAddedTOTPs(from: toImport)
                    status = store.l("Imported \(summary.added) items (\(summary.withTOTPCount) 2FA, \(summary.wifiCount) Wi-Fi) into local Keychain AES-256-GCM storage.")
                    error = nil
                    rawInputText = ""
                    previewEntries = []
                    selectedPreviewIDs = []
                    if summary.wifiCount > 0 && summary.withTOTPCount == 0 {
                        onImported(.wifiNetworks)
                    } else {
                        onImported(activeFocus)
                    }
                    H2Haptic.success()
                } else if preview.parsedTotal > 0 {
                    status = store.l("All \(preview.parsedTotal) items were already in your vault.")
                    error = nil
                }
            } label: {
                Label(
                    chosenEntries.isEmpty ? store.l("Select Items Above to Import") : store.l("Import Selected (\(chosenEntries.count))"),
                    systemImage: "arrow.down.circle.fill"
                )
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(chosenEntries.isEmpty && readyCount > 0)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func previewChecklistRow(entry: PasswordVaultEntry, isDup: Bool, isChecked: Bool) -> some View {
        let checkTint: Color = isDup ? Color.secondary : (isChecked ? Color.green : Color.secondary)
        let titleTint: Color = isDup ? Color.secondary : H2Theme.primaryText
        let iconTint: Color = entry.itemKind == .wifi ? Color.teal : (entry.hasTOTP ? Color.cyan : store.activeAccent.inkHighlight)

        return Button {
            guard !isDup else { return }
            if isChecked {
                selectedPreviewIDs.remove(entry.id)
            } else {
                selectedPreviewIDs.insert(entry.id)
            }
            H2Haptic.tap()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isDup ? "checkmark.seal.fill" : (isChecked ? "checkmark.circle.fill" : "circle"))
                    .foregroundStyle(checkTint)
                Image(systemName: entry.itemKind == .wifi ? "wifi" : (entry.itemKind == .totp ? "lock.shield.fill" : "key.fill"))
                    .font(.caption.bold())
                    .foregroundStyle(iconTint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title.isEmpty ? entry.wifiSSID : entry.title)
                        .font(.caption.bold())
                        .foregroundStyle(titleTint)
                        .lineLimit(1)
                    Text(entry.itemKind == .wifi
                         ? "Wi-Fi · \(entry.wifiSecurity)"
                         : (entry.username.isEmpty ? entry.domainLabel : entry.username))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if isDup {
                    Text(store.l("Saved"))
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(.secondary)
                } else if entry.hasTOTP {
                    Text("2FA")
                        .font(.system(size: 10, weight: .black))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.22), in: Capsule())
                        .foregroundStyle(.cyan)
                } else if entry.itemKind == .wifi {
                    Text("Wi-Fi")
                        .font(.system(size: 10, weight: .black))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.teal.opacity(0.22), in: Capsule())
                        .foregroundStyle(.teal)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(H2Theme.obsidianSurface.opacity(isDup ? 0.5 : 1), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private var importedLiveCodesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(store.l("Live 2FA Codes Ready"), systemImage: "clock.badge.checkmark.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.green)

            ForEach(recentlyImportedTOTPs.prefix(5)) { entry in
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let code = entry.liveTOTPCode(at: ctx.date) ?? "------"
                    let rem = entry.totpSecondsRemaining(at: ctx.date)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.title).font(.caption.bold())
                            if !entry.username.isEmpty {
                                Text(entry.username).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(code)
                            .font(.system(.title3, design: .monospaced, weight: .black))
                            .foregroundStyle(rem <= 5 ? .orange : .green)
                        Text("\(rem)s")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .trailing)
                    }
                    .padding(10)
                    .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private var advancedAndBackupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            DisclosureGroup(store.l("Manual Text Entry & .h2vault Restore"), isExpanded: $showingManualPaste) {
                VStack(alignment: .leading, spacing: 10) {
                    TextEditor(text: $rawInputText)
                        .frame(minHeight: 100)
                        .font(.system(.caption, design: .monospaced))
                        .padding(6)
                        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))
                        .onChange(of: rawInputText) { _, newValue in
                            syncPreviewSelection(for: newValue)
                        }

                    Button {
                        showingEncryptedImporter = true
                    } label: {
                        Label(store.l("Restore Encrypted .h2vault Backup"), systemImage: "lock.doc.fill")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
            }
            .font(.caption.bold())
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    // MARK: - Actions & Clipboard Helpers

    private func syncPreviewSelection(for raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            previewEntries = []
            selectedPreviewIDs = []
            return
        }
        let preview = PasswordVaultStore.shared.previewImport(trimmed)
        previewEntries = preview.entries
        let existing = PasswordVaultStore.shared.entries
        selectedPreviewIDs = Set(
            preview.entries
                .filter { !PasswordVaultStore.isDuplicateCandidate($0, existing: existing) }
                .map(\.id)
        )
        previewKindFilter = .all
    }

    private func readClipboardString() -> String {
        #if canImport(UIKit)
        return UIPasteboard.general.string ?? ""
        #elseif canImport(AppKit)
        return NSPasteboard.general.string(forType: .string) ?? ""
        #else
        return ""
        #endif
    }

    private func pasteFromClipboardIntoPreview() {
        error = nil
        deleteFeedback = nil
        let clip = readClipboardString().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clip.isEmpty else {
            error = store.l("Your clipboard is empty. Copy passwords, CSV, otpauth:// links, a 2FA setup key, or Wi-Fi info first.")
            return
        }
        processScannedOrPastedPayload(clip, source: "Clipboard")
    }

    private func processScannedOrPastedPayload(_ payload: String, source: String) {
        error = nil
        deleteFeedback = nil
        pendingRawSecret = nil

        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        // If it's a single raw Base32 setup key (no URL/CSV/Wi-Fi metadata), let the user tag its name in 1 tap.
        if !trimmed.contains("://"),
           !trimmed.uppercased().hasPrefix("WIFI:"),
           !trimmed.contains(","),
           !trimmed.contains("\n"),
           let single = PasswordVaultEntry.parseStandaloneSecret(trimmed) {
            pendingRawSecret = single.totpSecret
            status = store.l("2FA setup key detected from \(source). Pick a quick label and tap Save.")
            H2Haptic.tap()
            return
        }

        rawInputText = trimmed
        syncPreviewSelection(for: trimmed)
        let preview = PasswordVaultStore.shared.previewImport(trimmed)
        if preview.parsedTotal == 0 {
            showingManualPaste = true
            error = store.l("No valid passwords, 2FA secrets, or Wi-Fi networks found in \(source). Check format or edit below.")
            return
        }

        let shouldAutoSave = autoImportAutomatically || source == "QR Camera" || source == "QR Photo"
        if shouldAutoSave {
            let summary = PasswordVaultStore.shared.importSelectedEntries(previewEntries, favoriteImported: favoriteImported)
            captureRecentlyAddedTOTPs(from: previewEntries)
            if summary.added > 0 {
                status = store.l("Auto-imported \(summary.added) items (\(summary.withTOTPCount) 2FA, \(summary.wifiCount) Wi-Fi) from \(source)!")
                rawInputText = ""
                previewEntries = []
                selectedPreviewIDs = []
                onImported(summary.wifiCount > 0 && summary.withTOTPCount == 0 ? .wifiNetworks : activeFocus)
                H2Haptic.success()
            } else {
                status = store.l("All \(summary.parsedTotal) items from \(source) are already saved.")
                rawInputText = ""
                previewEntries = []
                selectedPreviewIDs = []
            }
        } else {
            status = store.l("Found \(preview.parsedTotal) items (\(preview.sourceLabel)). Uncheck any items you want to skip, then tap Import Selected.")
            H2Haptic.tap()
        }
    }

    private func handleQRPhotoPick(_ pick: PhotosPickerItem) async {
        isReadingQRPhoto = true
        defer {
            isReadingQRPhoto = false
            qrPhotoPick = nil
        }
        guard let data = try? await pick.loadTransferable(type: Data.self) else {
            error = store.l("Could not load selected photo.")
            return
        }
        guard let detected = await VaultBarcodeService.detectBarcode(in: data) else {
            error = store.l("No QR code detected in that photo. Make sure the full 2FA or Wi-Fi QR square is visible.")
            return
        }
        processScannedOrPastedPayload(detected.value, source: "QR Photo")
    }

    private func handleImportedFileResult(_ result: Result<URL, Error>, offerDeleteAfterImport: Bool) {
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        if let data = try? Data(contentsOf: url),
           let raw = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
            let preview = PasswordVaultStore.shared.previewImport(raw)
            guard preview.parsedTotal > 0 else {
                status = nil
                error = store.l("No valid password, 2FA, or Wi-Fi entries found in \(url.lastPathComponent).")
                return
            }

            if autoImportAutomatically {
                let summary = PasswordVaultStore.shared.importUniversalDetailed(raw, favoriteImported: favoriteImported)
                pendingSummary = summary
                captureRecentlyAddedTOTPs(from: preview.entries)
                if summary.added > 0 {
                    status = store.l("Auto-imported \(summary.added) items from \(url.lastPathComponent) (\(summary.withTOTPCount) 2FA, \(summary.wifiCount) Wi-Fi).")
                    error = nil
                    if offerDeleteAfterImport { pendingCSVURLToDelete = url }
                    onImported(summary.wifiCount > 0 && summary.withTOTPCount == 0 ? .wifiNetworks : activeFocus)
                    H2Haptic.success()
                } else {
                    status = store.l("All \(summary.parsedTotal) items from \(url.lastPathComponent) were already in your vault.")
                    error = nil
                    if offerDeleteAfterImport { pendingCSVURLToDelete = url }
                }
            } else {
                rawInputText = raw
                syncPreviewSelection(for: raw)
                status = store.l("Loaded \(preview.parsedTotal) items from \(url.lastPathComponent). Choose specific entries below or tap Import Selected.")
                error = nil
                H2Haptic.tap()
            }
        } else {
            error = store.l("Could not read \(url.lastPathComponent) in memory.")
        }
    }

    private func captureRecentlyAddedTOTPs(from parsed: [PasswordVaultEntry]) {
        let withTOTP = parsed.filter(\.hasTOTP)
        if !withTOTP.isEmpty {
            recentlyImportedTOTPs = withTOTP
        }
    }

    private func deleteSourceCSVFile(at url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        var deletionError: NSError?
        var coordError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordError) { targetURL in
            do {
                try FileManager.default.removeItem(at: targetURL)
            } catch {
                deletionError = error as NSError
            }
        }

        if deletionError == nil && coordError == nil {
            deleteFeedback = store.l("Deleted \(url.lastPathComponent) safely.")
            H2Haptic.success()
        } else {
            let reason = (deletionError ?? coordError)?.localizedDescription ?? "Permission blocked by file provider."
            deleteFeedback = store.l("iOS file provider blocked automatic deletion (\(reason)). Please open the Files app → delete \(url.lastPathComponent) and clear Recently Deleted.")
        }
    }
}

private struct PasswordVaultExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var password = ""
    @State private var confirm = ""
    @State private var exportURL: URL?
    @State private var csvURL: URL?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(store.l("Vault backup password (8+ chars)"), text: $password)
                    SecureField(store.l("Confirm password"), text: $confirm)
                    if let error { Text(error).font(.caption).foregroundStyle(.red) }
                    Button(store.l("Create Encrypted .h2vault")) {
                        self.error = nil
                        do {
                            let data = try PasswordVaultStore.shared.exportEncryptedVault(password: password)
                            let url = FileManager.default.temporaryDirectory.appendingPathComponent("BUDget-Passwords.h2vault")
                            try data.write(to: url, options: [.atomic, .completeFileProtection])
                            exportURL = url
                            password = ""; confirm = ""
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                    .disabled(password.count < 8 || password != confirm)
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label(store.l("Share Encrypted Vault File"), systemImage: "square.and.arrow.up.fill")
                        }
                    }
                } header: {
                    Text(store.l("Encrypted Vault Backup (.h2vault)"))
                } footer: {
                    Text(store.l("Recommended for backups: AES-256-GCM encrypted with your chosen passphrase."))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    Button {
                        Task { await prepareCSVExport() }
                    } label: {
                        Label(store.l("Export CSV for Apple Passwords / Chrome"), systemImage: "tablecells.badge.ellipsis")
                    }
                    if let csvURL {
                        ShareLink(item: csvURL) {
                            Label(store.l("Share Plaintext CSV File"), systemImage: "square.and.arrow.up")
                                .foregroundStyle(.orange)
                        }
                    }
                } header: {
                    Text(store.l("Migrate to Apple Passwords / Chrome"))
                } footer: {
                    Text(store.l("Warning: CSV files are not encrypted. Delete the exported CSV file immediately after importing it into Apple Passwords or your browser."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Export Vault"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(store.l("Close")) { dismiss() } } }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func prepareCSVExport() async {
        error = nil
        let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: "Authorize CSV password export")
        guard outcome.succeeded else {
            error = outcome.failureMessage ?? "Authentication required."
            return
        }
        let csv = PasswordVaultStore.shared.exportCSV()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BUDget-Passwords-Apple-Import.csv")
        do {
            try Data(csv.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            csvURL = url
            H2Haptic.success()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
private struct PasskeyRecoveryKitSheet: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var vault = PasswordVaultStore.shared

    @State private var includeSecrets = false
    @State private var copied = false

    private var kitText: String {
        vault.recoveryKitMarkdown(includeSecrets: includeSecrets)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle(isOn: $includeSecrets) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Include 2FA URIs & Recovery Codes"))
                                    .font(.subheadline.bold())
                                Text(store.l("Keep off for an index-only sheet; turn on for full offline paper backup."))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(store.activeAccent.primary)
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                        Text(kitText)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 16))
                            .textSelection(.enabled)

                        HStack(spacing: 12) {
                            Button {
                                H2Clipboard.copy(kitText, expiresAfter: 90)
                                copied = true
                                H2Haptic.success()
                            } label: {
                                Label(copied ? store.l("Copied!") : store.l("Copy Kit"), systemImage: copied ? "checkmark" : "doc.on.doc")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(store.activeAccent.primary)

                            ShareLink(item: kitText) {
                                Label(store.l("Share / Print"), systemImage: "square.and.arrow.up")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Passkey & Recovery Kit"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Close")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

