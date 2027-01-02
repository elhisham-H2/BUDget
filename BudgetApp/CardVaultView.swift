import AVFoundation
import SwiftUI
import PhotosUI
import Vision
#if canImport(UIKit)
import UIKit
#endif
#if canImport(PassKit)
import PassKit
#endif
#if canImport(VisionKit) && os(iOS)
import VisionKit
#endif

// MARK: - Vault Home

struct CardVaultView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @ObservedObject private var nearby = NearbyCardService.shared
    @Environment(\.scenePhase) private var scenePhase

    /// Item to open right after unlocking (e.g. from a nearby notification).
    var initialItemId: UUID? = nil

    @State private var editingItem: VaultItem?
    @State private var viewingItem: VaultItem?
    @State private var searchText = ""
    @State private var isUnlocking = false
    @State private var importingPasses = false
    @State private var showingPasswordVault = false
    @State private var startPasswordVaultWithCSV = false
    @State private var passwordVaultImportFocus: PasswordImportFocus = .applePasswords
    @State private var showingDocLocker = false
    @State private var showingReorderSheet = false
    @State private var showingStocardCatalog = false
    @AppStorage("h2_vault_sort_mode_v1") private var sortMode: VaultSortMode = .mostUsed
    @AppStorage(VaultLayout.key) private var layout = VaultLayout.stack
    @AppStorage(SecureVaultStore.watchSyncDefaultsKey) private var watchPassSync = true

    private var filtered: [VaultItem] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let matching: [VaultItem]
        if query.isEmpty {
            matching = vault.visibleItems
        } else {
            matching = vault.visibleItems.filter { item in
                item.title.localizedCaseInsensitiveContains(query)
                || item.issuer.localizedCaseInsensitiveContains(query)
                || item.holderName.localizedCaseInsensitiveContains(query)
                || item.kind.rawValue.localizedCaseInsensitiveContains(query)
                || item.number.localizedCaseInsensitiveContains(query)
                || item.notes.localizedCaseInsensitiveContains(query)
                || item.linkedPlaces.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }
        return VaultSortMode.sort(matching, mode: sortMode, customOrderIDs: SecureVaultStore.customOrderIDs())
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                if vault.isUnlocked || !vault.openItems.isEmpty {
                    cardList
                } else {
                    lockedContent
                }
            }
            .navigationTitle(store.l("Cards & IDs"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        vault.lock()
                        dismiss()
                    }
                }
                if vault.isUnlocked || !vault.openItems.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button {
                                H2Haptic.tap()
                                showingStocardCatalog = true
                            } label: {
                                Label(store.l("Add Loyalty Card (Stocard Style)"), systemImage: "barcode.viewfinder")
                            }
                            Button {
                                Task {
                                    if !vault.isUnlocked { await unlock() }
                                    if vault.isUnlocked { importingPasses = true }
                                }
                            } label: {
                                Label(store.l("Import cards / Stocard CSV"), systemImage: "square.and.arrow.down")
                            }
                            Button {
                                passwordVaultImportFocus = .applePasswords
                                startPasswordVaultWithCSV = true
                                showingPasswordVault = true
                            } label: {
                                Label(store.l("Import from Apple Passwords"), systemImage: "key.fill")
                            }
                            Button {
                                passwordVaultImportFocus = .microsoftAuthenticator
                                startPasswordVaultWithCSV = true
                                showingPasswordVault = true
                            } label: {
                                Label(store.l("Import 2FA (Microsoft Authenticator)"), systemImage: "qrcode.viewfinder")
                            }
                            Divider()
                            ForEach(VaultItemKind.allCases) { kind in
                                Button {
                                    editingItem = VaultItem(kind: kind, title: kind == .membership ? "" : kind.rawValue)
                                } label: {
                                    Label(H2L10n.t(kind.rawValue), systemImage: kind.icon)
                                }
                            }
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                    }
                }
            }
            .modifier(PassImporter(isPresented: $importingPasses))
            .sheet(item: $editingItem) { item in
                VaultItemEditor(item: item)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingPasswordVault) {
                PasswordVaultView(startWithCSVImport: startPasswordVaultWithCSV, initialImportFocus: passwordVaultImportFocus)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingDocLocker) {
                EncryptedDocLockerView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingReorderSheet) {
                VaultReorderSheet(sortMode: $sortMode)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingStocardCatalog) {
                StocardQuickAddSheet { saved in
                    viewingItem = saved
                }
                .environmentObject(store)
            }
            .sheet(item: $viewingItem) { item in
                VaultItemDetailView(itemId: item.id) { toEdit in
                    viewingItem = nil
                    // Presenting a second sheet while the first is still dismissing gets dropped by SwiftUI.
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        editingItem = toEdit
                    }
                }
                .environmentObject(store)
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    PrivacyShieldController.shared.setVisible(false, reason: .vault)
                case .inactive:
                    // Camera, permission pop-ups, Face ID and Control Center make the app inactive briefly.
                    // Don't lock for those — just cover the vault in case this is the App Switcher.
                    if vault.isUnlocked || editingItem != nil {
                        PrivacyShieldController.shared.setVisible(true, reason: .vault)
                    }
                case .background:
                    if vault.isUnlocked || editingItem != nil {
                        PrivacyShieldController.shared.setVisible(true, reason: .vault)
                    }
                    vault.lock()
                @unknown default:
                    break
                }
            }
            .task {
                vault.loadOpenItems()
                vault.syncWatchPasses(enabled: watchPassSync)
                await vault.scheduleExpiryReminders()
                if let initialItemId, let item = vault.visibleItems.first(where: { $0.id == initialItemId }) {
                    viewingItem = item
                } else if !vault.isUnlocked, initialItemId != nil || vault.openItems.isEmpty {
                    await unlock()
                    vault.syncWatchPasses(enabled: watchPassSync)
                    await vault.scheduleExpiryReminders()
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func unlock(usePasscodeOnly: Bool = false) async {
        guard !isUnlocking else { return }
        isUnlocking = true
        defer { isUnlocking = false }
        if await vault.unlock(usePasscodeOnly: usePasscodeOnly), let initialItemId, let item = vault.items.first(where: { $0.id == initialItemId }) {
            viewingItem = item
        }
    }

    private var lockedContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BuddyHero(label: store.l("Only you can open it"), amount: store.l("Locked."), note: store.l("Kept on this iPhone. Never synced or shared."), place: .wallet)
                bigButton(
                    vault.lastError != nil
                        ? "Try \(NotificationAndSecurityService.biometryDisplayName()) Again"
                        : "Unlock with \(NotificationAndSecurityService.biometryDisplayName())",
                    icon: NotificationAndSecurityService.biometrySystemImage()
                ) { Task { await unlock() } }
                    .disabled(isUnlocking)
                if vault.lastError != nil, NotificationAndSecurityService.hasDevicePasscode {
                    Button {
                        Task { await unlock(usePasscodeOnly: true) }
                    } label: {
                        Label(store.l("Open with iPhone Passcode"), systemImage: "key.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                            .overlay(Capsule().stroke(H2Theme.subtleStroke, lineWidth: 1))
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .buttonStyle(.h2Press)
                    .disabled(isUnlocking)
                }
                if let error = vault.lastError {
                    Text(error).font(.subheadline).foregroundStyle(H2Theme.pop(BuddyPlace.money.tint))
                }
                HealthCardButton(showsAddWhenMissing: true, allowsEditing: true)
            }
            .padding()
            .h2ReadableWidth()
        }
    }

    private func bigButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(store.l(title), systemImage: icon)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(H2Theme.obsidianBlack)
                .frame(maxWidth: .infinity, minHeight: 66)
                .background(H2Theme.primaryText, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    /// Everything that needs Face ID, behind one button.
    private var unlockRow: some View {
        VStack(spacing: 8) {
            bigButton("Show my IDs & payment cards", icon: NotificationAndSecurityService.biometrySystemImage()) { Task { await unlock() } }
                .disabled(isUnlocking)
            Text(store.l("Your passport, licence & ID also ask for their PIN."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    private var addHealthCard: some View {
        Button { editingItem = VaultItem(kind: .healthCard, title: VaultItemKind.healthCard.rawValue) } label: {
            Label(store.l("Add your health card, so it's easy to find in an emergency"), systemImage: "cross.case.fill")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(H2Theme.primaryText)
                .padding(16)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
        .buttonStyle(.plain)
    }

    private var cardList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                H2WatchPinTipBanner()
                VStack(spacing: 10) {
                    Button {
                        startPasswordVaultWithCSV = false
                        showingPasswordVault = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "key.viewfinder")
                                .font(.title3.bold())
                                .foregroundStyle(.green)
                                .frame(width: 40, height: 40)
                                .background(Color.green.opacity(0.16), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Password Vault & 2FA"))
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                Text(store.l("AES-256-GCM encrypted logins, live OTP codes & health audit"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)

                    Divider().opacity(0.4)

                    HStack(spacing: 8) {
                        Button {
                            passwordVaultImportFocus = .applePasswords
                            startPasswordVaultWithCSV = true
                            showingPasswordVault = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "key.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(.green)
                                Text(store.l("Apple Passwords"))
                                    .font(.caption.bold())
                                    .foregroundStyle(H2Theme.primaryText)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background(Color.green.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            passwordVaultImportFocus = .microsoftAuthenticator
                            startPasswordVaultWithCSV = true
                            showingPasswordVault = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.caption.bold())
                                    .foregroundStyle(.cyan)
                                Text(store.l("Microsoft 2FA"))
                                    .font(.caption.bold())
                                    .foregroundStyle(H2Theme.primaryText)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background(Color.cyan.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                Button {
                    showingDocLocker = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "lock.doc.fill")
                            .font(.title3.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .frame(width: 40, height: 40)
                            .background(store.activeAccent.primary.opacity(0.18), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l("Encrypted PDF & Document Locker"))
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)
                            Text(store.l("Scan multi-page docs, run on-device OCR & search encrypted PDFs"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                }
                .buttonStyle(.plain)

                if !vault.expiringSoonItems.isEmpty {
                    expiringSoonBanner
                }

                if !nearby.suggestions.isEmpty {
                    nearbySection
                }
                if vault.visibleItems.isEmpty {
                    emptyState
                } else {
                    layoutPicker
                    vaultOrderBar
                    let health = filtered.filter { $0.kind == .healthCard }
                    if !health.isEmpty {
                        section(title: "For emergencies", items: health)
                    } else if vault.healthCard == nil, searchText.isEmpty {
                        addHealthCard
                    }
                    if !vault.isUnlocked { unlockRow }
                    let favorites = filtered.filter { $0.isFavorite && $0.kind != .healthCard }
                    if !favorites.isEmpty {
                        section(title: "Favourites", items: favorites)
                    }
                    ForEach(VaultItemKind.allCases) { kind in
                        let items = filtered.filter { $0.kind == kind && !$0.isFavorite && kind != .healthCard }
                        if !items.isEmpty {
                            section(title: kind.rawValue, items: items)
                        }
                    }
                }
                RewardsHintCard(cards: vault.visibleItems.map { "\($0.title) \($0.issuer)" }) { program in
                    editingItem = VaultItem(kind: .membership, title: program)
                }
                if vault.isUnlocked { CreditHealthPanel() }
                watchSyncSettings
                nearbySettings
            }
            .padding()
        }
        .searchable(text: $searchText, prompt: "Search cards & IDs")
    }

    private var vaultOrderBar: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(VaultSortMode.allCases) { mode in
                    Button {
                        H2Haptic.tap()
                        withAnimation(.snappy) { sortMode = mode }
                    } label: {
                        Label(store.l(mode.rawValue), systemImage: sortMode == mode ? "checkmark" : mode.icon)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: sortMode.icon)
                    Text(store.l(sortMode.rawValue))
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .font(.caption.bold())
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(store.activeAccent.primary.opacity(0.2), in: Capsule())
                .foregroundStyle(store.activeAccent.inkHighlight)
            }

            Button {
                Task {
                    if !vault.isUnlocked { _ = await vault.unlock() }
                    if vault.isUnlocked {
                        sortMode = .customOrder
                        showingReorderSheet = true
                    }
                }
            } label: {
                Label(store.l("Reorganize"), systemImage: "arrow.up.arrow.down.circle.fill")
                    .font(.caption.bold())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(H2Theme.obsidianElevated, in: Capsule())
                    .foregroundStyle(H2Theme.primaryText)
            }
            .buttonStyle(.plain)

            Spacer()

            Text("\(filtered.count)")
                .font(.caption2.monospacedDigit().bold())
                .foregroundStyle(.secondary)
        }
    }

    private var layoutPicker: some View {
        HStack(spacing: 8) {
            ForEach(VaultLayout.allCases) { choice in
                let isOn = choice == layout
                Button { withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { layout = choice } } label: {
                    VStack(spacing: 6) {
                        Image(systemName: choice.icon).font(.system(size: 20, weight: .bold))
                        Text(store.l(choice.title)).font(.system(.footnote, design: .rounded, weight: .heavy))
                    }
                    .foregroundStyle(isOn ? H2Theme.obsidianBlack : H2Theme.primaryText)
                    .frame(maxWidth: .infinity, minHeight: 66)
                    .background(isOn ? H2Theme.primaryText : H2Theme.obsidianElevated, in: .rect(cornerRadius: 24, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: layout)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add your first card")
                .h2Heading()
            Text("Snap a photo, scan its barcode or QR code, and BUDget keeps it ready at the checkout.")
                .font(.caption)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                quickAdd(.membership, title: "Scene+", places: VaultPlacePresets.suggestions(for: "Scene+"))
                quickAdd(.driversLicense, title: "Driver's Licence")
                quickAdd(.healthCard, title: "Health Card")
                quickAdd(.passport, title: "Passport")
                quickAdd(.creditCard, title: "Credit Card")
                quickAdd(.membership, title: "PC Optimum", places: VaultPlacePresets.suggestions(for: "PC Optimum"))
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
    }

    private func quickAdd(_ kind: VaultItemKind, title: String, places: [String] = []) -> some View {
        Button {
            var item = VaultItem(kind: kind, title: title)
            item.linkedPlaces = places
            if kind == .membership { item.barcodeFormat = .code128 }
            editingItem = item
        } label: {
            Label(H2L10n.t(title), systemImage: kind.icon)
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                .padding(.horizontal, 18)
                .background(Color(hex: kind.defaultColorHex) ?? H2Theme.obsidianElevated, in: .rect(cornerRadius: 28, style: .continuous))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private func section(title: String, items: [VaultItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(H2L10n.t(title))
                .h2Heading()
            VaultCards(items: items, layout: layout) { viewingItem = $0 }
        }
    }

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.l("You're close by"))
                .h2Heading()
            ForEach(nearby.suggestions) { suggestion in
                if let item = vault.visibleItems.first(where: { $0.id == suggestion.itemId }) {
                    Button { viewingItem = item } label: {
                        HStack {
                            Text("Use \(item.title) at \(suggestion.placeName)")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                            Spacer()
                            Text("\(Int(suggestion.distanceMeters)) m")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(Color.green.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var nearbySettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { nearby.isEnabled },
                set: { newValue in Task { newValue ? await nearby.enable() : await nearby.disable() } }
            )) {
                Label("Suggest cards near linked places", systemImage: "location.circle.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
            }
            .tint(store.activeAccent.primary)
            Text(nearby.isEnabled ? nearby.statusText : "Link places to a card (Scene+ → Cineplex, Rec Room) and BUDget reminds you to use it once you've been there for a while. Choose \"Always\" location access so it works with the app closed.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if nearby.isEnabled {
                NearbyFeelPicker()
                Button("Refresh nearby places") { Task { await nearby.refresh() } }
                    .font(.caption.weight(.bold))
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private var expiringSoonBanner: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(store.l("Expiring Soon"))
                    .h2Heading()
                Spacer()
                Text("\(vault.expiringSoonItems.count)")
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.22), in: Capsule())
                    .foregroundStyle(.orange)
            }
            ForEach(vault.expiringSoonItems.prefix(4)) { item in
                let exp = item.expiryDate ?? Date()
                let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: exp)).day ?? 0
                Button {
                    viewingItem = item
                } label: {
                    HStack {
                        Image(systemName: item.kind.icon)
                            .foregroundStyle(days < 0 ? .red : .orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title.isEmpty ? store.l(item.kind.rawValue) : item.title)
                                .font(.subheadline.bold())
                                .foregroundStyle(H2Theme.primaryText)
                            Text(days < 0 ? store.l("Expired") : String(format: store.l("Expires in %d days"), days))
                                .font(.caption2)
                                .foregroundStyle(days < 0 ? .red : .orange)
                        }
                        Spacer()
                        Text(exp.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var watchSyncSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $watchPassSync) {
                Label(store.l("Sync Checkout Barcodes to Apple Watch"), systemImage: "applewatch.radiowaves.left.and.right")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
            }
            .tint(store.activeAccent.primary)
            .onChange(of: watchPassSync) { _, enabled in
                vault.syncWatchPasses(enabled: enabled)
            }
            Text(store.l("Shares non-sensitive membership, gift card, and ticket barcodes with your Watch. IDs, PINs, and payment cards never leave iPhone."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }
}

// MARK: - Vault Sorting & Reorganize

nonisolated enum VaultSortMode: String, CaseIterable, Identifiable, Sendable {
    case mostUsed = "Most Used First"
    case customOrder = "Custom Order"
    case favoritesFirst = "Favourites First"
    case alphabetical = "A–Z"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .mostUsed: return "flame.fill"
        case .customOrder: return "line.3.horizontal"
        case .favoritesFirst: return "star.fill"
        case .alphabetical: return "textformat.abc"
        }
    }

    static func sort(_ items: [VaultItem], mode: VaultSortMode, customOrderIDs: [UUID] = []) -> [VaultItem] {
        switch mode {
        case .customOrder:
            guard !customOrderIDs.isEmpty else { return items }
            let lookup = Dictionary(uniqueKeysWithValues: customOrderIDs.enumerated().map { ($0.element, $0.offset) })
            return items.sorted { lhs, rhs in
                let li = lookup[lhs.id] ?? Int.max
                let ri = lookup[rhs.id] ?? Int.max
                if li != ri { return li < ri }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        case .mostUsed:
            return items.sorted { lhs, rhs in
                if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite && !rhs.isFavorite }
                if lhs.useCount != rhs.useCount { return lhs.useCount > rhs.useCount }
                return (lhs.lastUsedAt ?? .distantPast) > (rhs.lastUsedAt ?? .distantPast)
            }
        case .favoritesFirst:
            return items.sorted { lhs, rhs in
                if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite && !rhs.isFavorite }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        case .alphabetical:
            return items.sorted { lhs, rhs in
                lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        }
    }
}

struct VaultReorderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @Binding var sortMode: VaultSortMode
    var passesOnly: Bool = false
    @State private var reorderError: String?

    private var reorderableItems: [VaultItem] {
        let base = passesOnly
            ? vault.visibleItems.filter { $0.kind == .membership || $0.kind == .giftCard || $0.kind == .ticket }
            : vault.visibleItems
        return VaultSortMode.sort(base, mode: .customOrder, customOrderIDs: SecureVaultStore.customOrderIDs())
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker(store.l("Sort Order"), selection: $sortMode) {
                        ForEach(VaultSortMode.allCases) { mode in
                            Label(store.l(mode.rawValue), systemImage: mode.icon).tag(mode)
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l(passesOnly ? "Drag to Reorganize Passes & Points" : "Drag to Reorganize Cards & IDs")) {
                    ForEach(reorderableItems) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.kind.icon)
                                .foregroundStyle(Color(hex: item.colorHex) ?? store.activeAccent.inkHighlight)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title.isEmpty ? store.l(item.kind.rawValue) : item.title)
                                    .font(.subheadline.bold())
                                Text("\(item.kind.rawValue) • \(store.l("Used")) \(item.useCount)×")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if item.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.caption)
                                    .foregroundStyle(.yellow)
                            }
                        }
                    }
                    .onMove { source, destination in
                        do {
                            sortMode = .customOrder
                            try vault.moveVisibleItems(currentList: reorderableItems, fromOffsets: source, toOffset: destination)
                        } catch {
                            reorderError = error.localizedDescription
                        }
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            #if os(iOS)
            .environment(\.editMode, .constant(.active))
            #endif
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l(passesOnly ? "Reorganize Passes" : "Reorganize Cards & IDs"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }.fontWeight(.bold)
                }
            }
            .alert(store.l("Couldn't Save Order"), isPresented: Binding(get: { reorderError != nil }, set: { if !$0 { reorderError = nil } })) {
                Button(store.l("OK"), role: .cancel) { reorderError = nil }
            } message: {
                Text(reorderError ?? "")
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Layouts

/// How the cards are laid out. The same choice is used in the vault & on Home.
enum VaultLayout: String, CaseIterable, Identifiable {
    case stack, swipe, grid, list
    static let key = "h2_vault_layout_v1"
    var id: Self { self }

    var title: String {
        switch self {
        case .stack: return "Stack"
        case .swipe: return "Swipe"
        case .grid: return "Grid"
        case .list: return "List"
        }
    }

    var icon: String {
        switch self {
        case .stack: return "square.stack.fill"
        case .swipe: return "rectangle.split.3x1.fill"
        case .grid: return "square.grid.2x2.fill"
        case .list: return "list.bullet"
        }
    }
}

struct VaultCards: View {
    let items: [VaultItem]
    let layout: VaultLayout
    var onOpen: (VaultItem) -> Void

    @StateObject private var walletPresenter = AppleWalletPassPresenter()

    private func supportsAppleWallet(_ item: VaultItem) -> Bool {
        item.kind.opensFreely || item.kind == .insurance || item.kind == .other
    }

    private func copyNumber(_ item: VaultItem) {
        let value = item.barcodeValue.isEmpty ? item.number : item.barcodeValue
        guard !value.isEmpty else { return }
        #if canImport(UIKit) && !os(tvOS)
        UIPasteboard.general.string = value
        #endif
        H2Haptic.doubleTap()
    }

    var body: some View {
        Group {
            switch layout {
            case .stack:
                // One behind the other, like a real wallet, with 1-tap Add to Apple Wallet on every pass.
                VStack(spacing: -44) {
                    ForEach(items) { item in
                        ZStack(alignment: .topTrailing) {
                            card(item) { VaultCardFace(item: item, compact: true) }

                            if supportsAppleWallet(item) {
                                compactWalletPill(for: item)
                                    .padding(.top, 54)
                                    .padding(.trailing, 18)
                            }
                        }
                    }
                }
            case .swipe:
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(items) { item in
                            VStack(spacing: 10) {
                                card(item) { VaultCardFace(item: item) }
                                if supportsAppleWallet(item) {
                                    swipeWalletBar(for: item)
                                }
                            }
                            .containerRelativeFrame(.horizontal) { width, _ in items.count > 1 ? min(width * 0.86, 380) : min(width, 420) }
                            .scrollTransition { face, phase in
                                face.scaleEffect(phase.isIdentity ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.6)
                            }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
            case .grid:
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(items) { item in
                        ZStack(alignment: .bottomTrailing) {
                            card(item) { VaultTile(item: item) }

                            if supportsAppleWallet(item) {
                                iconWalletButton(for: item)
                                    .padding(12)
                            }
                        }
                    }
                }
            case .list:
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            card(item) { VaultRow(item: item) }
                            if supportsAppleWallet(item) {
                                iconWalletButton(for: item)
                                    .padding(.trailing, 14)
                            }
                        }
                        if item.id != items.last?.id { Divider().padding(.leading, 86) }
                    }
                }
                .padding(.vertical, 6)
                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 34, style: .continuous))
            }
        }
        .appleWalletPresenter(walletPresenter)
    }

    private func card(_ item: VaultItem, @ViewBuilder face: () -> some View) -> some View {
        Button {
            H2Haptic.cardPop()
            onOpen(item)
        } label: {
            face().contentShape(.rect)
        }
        .buttonStyle(.h2Press)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button {
                H2Haptic.cardPop()
                onOpen(item)
            } label: {
                Label(H2L10n.t("Show Barcode"), systemImage: "barcode.viewfinder")
            }
            if supportsAppleWallet(item) {
                Button {
                    walletPresenter.presentAddToAppleWallet(for: item)
                } label: {
                    Label(H2L10n.t("Add to Apple Wallet"), systemImage: "wallet.pass.fill")
                }
            }
            if !(item.barcodeValue.isEmpty && item.number.isEmpty) {
                Button {
                    copyNumber(item)
                } label: {
                    Label(H2L10n.t("Copy Number"), systemImage: "doc.on.doc")
                }
            }
            Button {
                _ = SecureVaultStore.shared.togglePinForOpenPass(id: item.id)
                H2Haptic.doubleTap()
            } label: {
                Label(H2L10n.t("Pin to Watch & Widgets"), systemImage: "star.fill")
            }
        }
    }

    private func compactWalletPill(for item: VaultItem) -> some View {
        Button {
            walletPresenter.presentAddToAppleWallet(for: item)
        } label: {
            HStack(spacing: 4) {
                if walletPresenter.signingItemId == item.id {
                    ProgressView().controlSize(.mini).tint(.white)
                } else {
                    Image(systemName: "wallet.pass.fill")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(H2L10n.t("Add to Apple Wallet"))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.black.opacity(0.86), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.32), lineWidth: 0.9))
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
        }
        .buttonStyle(.h2Press)
    }

    private func iconWalletButton(for item: VaultItem) -> some View {
        Button {
            walletPresenter.presentAddToAppleWallet(for: item)
        } label: {
            Group {
                if walletPresenter.signingItemId == item.id {
                    ProgressView().controlSize(.mini).tint(.white)
                } else {
                    Image(systemName: "wallet.pass.fill")
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(.black.opacity(0.86), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.34), lineWidth: 1))
        }
        .buttonStyle(.h2Press)
        .accessibilityLabel(H2L10n.t("Add to Apple Wallet"))
    }

    @ViewBuilder
    private func swipeWalletBar(for item: VaultItem) -> some View {
        HStack(spacing: 8) {
            #if os(iOS) && canImport(PassKit)
            if PKAddPassesViewController.canAddPasses() {
                AppleWalletAddButton(style: .blackOutline) {
                    walletPresenter.presentAddToAppleWallet(for: item)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
            }
            #else
            Button {
                walletPresenter.presentAddToAppleWallet(for: item)
            } label: {
                Label(H2L10n.t("Add to Apple Wallet"), systemImage: "wallet.pass.fill")
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(.black, in: .rect(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.h2Press)
            #endif

            Button {
                H2Haptic.cardPop()
                onOpen(item)
            } label: {
                Label(H2L10n.t("Barcode"), systemImage: item.barcodeFormat == .qr ? "qrcode" : "barcode")
                    .font(.caption.bold())
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(H2Theme.primaryText)
            }
            .buttonStyle(.h2Press)
        }
    }
}

private struct VaultTile: View {
    let item: VaultItem

    var body: some View {
        let ink = item.effectiveTextColor
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                if let emoji = item.customEmoji, !emoji.isEmpty {
                    Text(emoji).font(.system(size: 24))
                } else {
                    Image(systemName: CardStyle.icon(item)).font(.system(size: 24, weight: .bold))
                }
                Spacer()
                if let badge = item.tierBadge, !badge.isEmpty {
                    Text(badge.uppercased())
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.22), in: Capsule())
                }
                if item.isFavorite { Image(systemName: "star.fill").font(.system(size: 14, weight: .bold)) }
            }
            Spacer(minLength: 20)
            Text(item.title.isEmpty ? H2L10n.t(item.kind.rawValue) : item.title)
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.leading)
            HStack(spacing: 6) {
                Text(item.kind.needsPIN ? H2L10n.t("PIN") : item.maskedNumber)
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .opacity(0.85)
                    .lineLimit(1)
                if item.kind == .membership, !item.secondaryValue.isEmpty {
                    Spacer(minLength: 2)
                    Text(item.secondaryValue)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .lineLimit(1)
                }
            }
        }
        .foregroundStyle(ink)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .leading)
        .background { CardArt(item: item).clipShape(.rect(cornerRadius: 34, style: .continuous)) }
    }
}

private struct VaultRow: View {
    let item: VaultItem

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let emoji = item.customEmoji, !emoji.isEmpty {
                    Text(emoji).font(.system(size: 23))
                } else {
                    Image(systemName: CardStyle.icon(item))
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(item.effectiveTextColor)
                }
            }
            .frame(width: 54, height: 54)
            .background(LinearGradient(colors: CardStyle.colors(item), startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title.isEmpty ? H2L10n.t(item.kind.rawValue) : item.title)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(H2Theme.primaryText)
                        .lineLimit(1)
                    if let badge = item.tierBadge, !badge.isEmpty {
                        Text(badge.uppercased())
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    Text(item.kind.needsPIN ? H2L10n.t("PIN") : item.maskedNumber)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if (item.kind == .membership || item.kind == .giftCard), !item.secondaryValue.isEmpty {
                        Text("• \(item.secondaryValue)")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.yellow)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if item.isFavorite { Image(systemName: "star.fill").foregroundStyle(H2Theme.pop(BuddyPlace.travel.tint)) }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 78)
    }
}

// MARK: - Wallet Passes & Points Tab

enum PassWalletFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case points = "Points"
    case giftCards = "Gift Cards"
    case tickets = "Tickets"
    case favorites = "Favourites"
    case ids = "IDs & Health"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .all: return "wallet.pass.fill"
        case .points: return "star.circle.fill"
        case .giftCards: return "gift.fill"
        case .tickets: return "ticket.fill"
        case .favorites: return "heart.fill"
        case .ids: return "person.text.rectangle.fill"
        }
    }

    func matches(_ item: VaultItem) -> Bool {
        switch self {
        case .all: return true
        case .points: return item.kind == .membership
        case .giftCards: return item.kind == .giftCard
        case .tickets: return item.kind == .ticket
        case .favorites: return item.isFavorite
        case .ids:
            return item.kind == .healthCard || item.kind == .driversLicense || item.kind == .passport || item.kind == .idCard || item.kind == .insurance || item.kind == .other
        }
    }
}

/// Cute, 1-tap Passes & Points experience living directly inside the Wallet tab.
struct PassesAndPointsWalletView: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @ObservedObject private var nearby = NearbyCardService.shared
    @AppStorage("h2_vault_sort_mode_v1") private var sortMode: VaultSortMode = .mostUsed
    @AppStorage(VaultLayout.key) private var layout = VaultLayout.stack
    @AppStorage(SecureVaultStore.watchSyncDefaultsKey) private var watchPassSync = true

    @State private var selectedFilter: PassWalletFilter = .all
    @State private var searchText = ""
    @State private var viewingItem: VaultItem?
    @State private var editingItem: VaultItem?
    @State private var showingFullVault = false
    @State private var showingReorderSheet = false
    @State private var importingPasses = false
    @State private var showingStocardCatalog = false
    @State private var isUnlocking = false

    private var openAndUnlockedItems: [VaultItem] {
        vault.visibleItems
    }

    private var passItemsCount: Int {
        openAndUnlockedItems.filter { $0.kind == .membership || $0.kind == .giftCard || $0.kind == .ticket }.count
    }

    private var totalPoints: Int {
        openAndUnlockedItems.filter { $0.kind == .membership }.reduce(0) { $0 + ($1.pointsNumericBalance ?? 0) }
    }

    private var totalGiftBalances: Double {
        openAndUnlockedItems.filter { $0.kind == .giftCard }.reduce(0) { $0 + (SecureVaultStore.parseCurrencyBalance(from: $1.secondaryValue) ?? 0) }
    }

    private var filteredItems: [VaultItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let byFilter = openAndUnlockedItems.filter { selectedFilter.matches($0) }
        let byQuery: [VaultItem]
        if query.isEmpty {
            byQuery = byFilter
        } else {
            byQuery = byFilter.filter { item in
                item.title.localizedCaseInsensitiveContains(query)
                || item.issuer.localizedCaseInsensitiveContains(query)
                || item.number.localizedCaseInsensitiveContains(query)
                || item.secondaryValue.localizedCaseInsensitiveContains(query)
                || item.notes.localizedCaseInsensitiveContains(query)
                || item.linkedPlaces.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }
        return VaultSortMode.sort(byQuery, mode: sortMode, customOrderIDs: SecureVaultStore.customOrderIDs())
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                passesHeroCard
                quickAddPresetStrip
                searchAndFilterSection

                if !vault.expiringSoonItems.isEmpty {
                    passesExpiringCard
                }

                if !nearby.suggestions.isEmpty {
                    passesNearbyCard
                }

                passesMainSection

                if !vault.isUnlocked {
                    unlockProtectedIDsCard
                }

                watchAndTipsFooterCard

                Color.clear.frame(height: 80)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .background(Color.clear)
        .onAppear { vault.loadOpenItems() }
        .modifier(PassImporter(isPresented: $importingPasses))
        .sheet(item: $editingItem) { item in
            VaultItemEditor(item: item)
                .h2Sheet(store)
        }
        .sheet(item: $viewingItem) { item in
            VaultItemDetailView(itemId: item.id) { toEdit in
                viewingItem = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    editingItem = toEdit
                }
            }
            .h2Sheet(store)
        }
        .sheet(isPresented: $showingFullVault) {
            CardVaultView()
                .h2Sheet(store)
        }
        .sheet(isPresented: $showingReorderSheet) {
            VaultReorderSheet(sortMode: $sortMode, passesOnly: true)
                .h2Sheet(store)
        }
    }

    private var pointsEstimatedSummary: VaultPointsSummary {
        VaultPointsValuation.summarize(openAndUnlockedItems)
    }

    private var passesHeroCard: some View {
        BuddyHero(
            label: store.l("Passes & Points"),
            amount: "\(passItemsCount)",
            note: store.l("Loyalty cards, gift cards & tickets — ready in 1 tap."),
            place: .wallet,
            isShort: true
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    HeroAmount(label: store.l("Total Points"), amount: totalPoints.formatted())
                    HeroAmount(label: store.l("Points Est. Value"), amount: store.money(pointsEstimatedSummary.estimatedPointsCashValue))
                    HeroAmount(label: store.l("Gift Balances"), amount: store.money(totalGiftBalances))
                }
                HStack(spacing: 10) {
                    Button {
                        H2Haptic.tap()
                        showingStocardCatalog = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                            Text(store.l("Add Card"))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.white, in: Capsule())
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)

                    Button {
                        H2Haptic.tap()
                        showingFullVault = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                            Text(store.l("Full Vault & IDs"))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(.white.opacity(0.18), in: Capsule())
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)

                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var quickAddPresetStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Quick Add Pass or Brand"))
                        .h2Heading()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(store.l("Tap a brand to add in 1 second"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {
                    H2Haptic.tap()
                    showingStocardCatalog = true
                } label: {
                    Label(store.l("All Brands"), systemImage: "square.grid.2x2.fill")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(store.activeAccent.primary.opacity(0.18), in: Capsule())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(VaultPassPreset.all) { preset in
                        Button {
                            H2Haptic.tap()
                            editingItem = preset.makeVaultItem()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(preset.emoji)
                                        .font(.title2)
                                        .frame(width: 34, height: 34)
                                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    Spacer(minLength: 4)
                                    Text(preset.badge)
                                        .font(.system(size: 9, weight: .black, design: .rounded))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.white.opacity(0.2), in: Capsule())
                                }
                                Spacer(minLength: 2)
                                Text(preset.title)
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                                    .lineLimit(1)
                                Text("+ \(store.l("Add"))")
                                    .font(.caption2.bold())
                                    .opacity(0.85)
                            }
                            .foregroundStyle(Color(hex: preset.textHex) ?? .white)
                            .padding(12)
                            .frame(width: 132, height: 104, alignment: .leading)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: preset.startHex) ?? .purple, Color(hex: preset.endHex) ?? .black],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .stroke(.white.opacity(0.22), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.h2Press)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var searchAndFilterSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(store.l("Search passes, points, or gift cards..."), text: $searchText)
                    .h2Autocap(.never)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PassWalletFilter.allCases) { filter in
                        let isSelected = selectedFilter == filter
                        let count = openAndUnlockedItems.filter { filter.matches($0) }.count
                        Button {
                            H2Haptic.tap()
                            withAnimation(.snappy) { selectedFilter = filter }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: filter.icon)
                                    .font(.caption.bold())
                                Text(store.l(filter.rawValue))
                                    .font(.caption.bold())
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.caption2.monospacedDigit().bold())
                                        .opacity(0.8)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(isSelected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                            .foregroundStyle(isSelected ? .white : H2Theme.primaryText)
                            .overlay(Capsule().stroke(isSelected ? Color.clear : H2Theme.subtleStroke, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(VaultLayout.allCases) { choice in
                        let isOn = choice == layout
                        Button {
                            H2Haptic.tap()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { layout = choice }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: choice.icon)
                                Text(store.l(choice.title))
                            }
                            .font(.caption.bold())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(isOn ? H2Theme.obsidianBlack : H2Theme.primaryText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(isOn ? H2Theme.primaryText : H2Theme.obsidianElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Menu {
                        Picker(store.l("Sort Order"), selection: $sortMode) {
                            ForEach(VaultSortMode.allCases) { mode in
                                Label(store.l(mode.rawValue), systemImage: mode.icon).tag(mode)
                            }
                        }
                        Divider()
                        Button {
                            H2Haptic.tap()
                            showingReorderSheet = true
                        } label: {
                            Label(store.l("Drag to Reorganize"), systemImage: "arrow.up.arrow.down")
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: sortMode.icon)
                            Text(store.l("Sort"))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    Button {
                        H2Haptic.tap()
                        showingReorderSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.arrow.down")
                            Text(store.l("Reorganize"))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(store.activeAccent.primary.opacity(0.20), in: Capsule())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private var passesExpiringCard: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(store.l("Expiring Soon"))
                    .font(.subheadline.bold())
                    .foregroundStyle(H2Theme.primaryText)
                Spacer()
                Text("\(vault.expiringSoonItems.count)")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.22), in: Capsule())
                    .foregroundStyle(.orange)
            }
            ForEach(vault.expiringSoonItems.prefix(3)) { item in
                let exp = item.expiryDate ?? Date()
                let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: exp)).day ?? 0
                Button { viewingItem = item } label: {
                    HStack {
                        Text(item.customEmoji?.isEmpty == false ? (item.customEmoji ?? "") : "🏷️")
                        Text(item.title.isEmpty ? store.l(item.kind.rawValue) : item.title)
                            .font(.subheadline.bold())
                            .foregroundStyle(H2Theme.primaryText)
                        Spacer()
                        Text(days < 0 ? store.l("Expired") : String(format: store.l("Expires in %d days"), days))
                            .font(.caption2.bold())
                            .foregroundStyle(days < 0 ? .red : .orange)
                    }
                    .padding(10)
                    .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var passesNearbyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.l("You're close by"))
                .font(.subheadline.bold())
                .foregroundStyle(H2Theme.primaryText)
            ForEach(nearby.suggestions) { suggestion in
                if let item = vault.visibleItems.first(where: { $0.id == suggestion.itemId }) {
                    Button { viewingItem = item } label: {
                        HStack {
                            Text(item.customEmoji?.isEmpty == false ? (item.customEmoji ?? "") : "⭐️")
                            Text("\(store.l("Tap to show your")) \(item.title)")
                                .font(.subheadline.bold())
                                .foregroundStyle(H2Theme.primaryText)
                            Spacer()
                            Text("\(Int(suggestion.distanceMeters)) m")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(Color.green.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    @ViewBuilder
    private var passesMainSection: some View {
        if filteredItems.isEmpty {
            VStack(spacing: 12) {
                Text("🍿 ⭐️ 🎁 🎟️")
                    .font(.largeTitle)
                Text(store.l("Add a pass or points card"))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(H2Theme.primaryText)
                Text(store.l("Tap any brand above to add your loyalty points, gift cards, or event tickets in 1 second — or import a .pkpass file."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button {
                        H2Haptic.tap()
                        editingItem = VaultPassPreset.all.first?.makeVaultItem() ?? VaultItem(kind: .membership, title: "")
                    } label: {
                        Label(store.l("Add Pass"), systemImage: "plus.circle.fill")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(store.activeAccent.primary, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        H2Haptic.tap()
                        editingItem = VaultItem(kind: .membership, title: "")
                    } label: {
                        Label(store.l("Scan Barcode"), systemImage: "barcode.viewfinder")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(H2Theme.obsidianElevated, in: Capsule())
                            .foregroundStyle(H2Theme.primaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(22)
            .h2ObsidianCard(cornerRadius: 24, accent: store.activeAccent)
        } else {
            VaultCards(items: filteredItems, layout: layout) { viewingItem = $0 }
        }
    }

    private var unlockProtectedIDsCard: some View {
        Button {
            Task {
                guard !isUnlocking else { return }
                isUnlocking = true
                defer { isUnlocking = false }
                _ = await vault.unlock()
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                    .font(.title3.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .frame(width: 38, height: 38)
                    .background(store.activeAccent.primary.opacity(0.18), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Show my IDs & payment cards"))
                        .font(.subheadline.bold())
                        .foregroundStyle(H2Theme.primaryText)
                    Text(store.l("Passes & gift cards open freely; IDs require Face ID."))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isUnlocking { ProgressView() } else {
                    Image(systemName: "lock.open.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }
            .padding(14)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
        .buttonStyle(.plain)
        .disabled(isUnlocking)
    }

    private var watchAndTipsFooterCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $watchPassSync) {
                Label(store.l("Sync Checkout Barcodes to Apple Watch"), systemImage: "applewatch.radiowaves.left.and.right")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
            }
            .tint(store.activeAccent.primary)
            .onChange(of: watchPassSync) { _, enabled in
                vault.syncWatchPasses(enabled: enabled)
            }
            Text(store.l("Tap ★ on any pass to pin it to Apple Watch & Home Screen Widgets, or import .pkpass files saved from Mail or Safari."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }
}

// MARK: - Vault on Home

/// The passes & health card, right on Home. Everything else still waits for Face ID.
struct HomeVault: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @AppStorage(VaultLayout.key) private var layout = VaultLayout.stack
    @State private var shown: VaultItem?
    @State private var editingItem: VaultItem?
    @State private var showingVault = false
    @State private var showingStocardPicker = false

    /// The health card is always first, so it's easy to find in an emergency.
    private var cards: [VaultItem] {
        let health = vault.openItems.filter { $0.kind == .healthCard }
        let rest = vault.openItems.filter { $0.kind != .healthCard }
        return Array((health + rest.filter(\.isFavorite) + rest.filter { !$0.isFavorite }).prefix(3))
    }

    var body: some View {
        if !store.isKidRestrictedMode {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text(store.l("Passes & IDs")).h2Heading()
                    Spacer()
                    Menu {
                        ForEach(VaultPassPreset.all) { preset in
                            Button {
                                H2Haptic.tap()
                                editingItem = preset.makeVaultItem()
                            } label: {
                                Label("\(preset.emoji) \(preset.title)", systemImage: preset.symbol)
                            }
                        }
                        Divider()
                        Button {
                            showingStocardPicker = true
                        } label: {
                            Label(store.l("Browse 35+ Brands (Stocard Style)"), systemImage: "bag.fill")
                        }
                        Button {
                            editingItem = VaultItem(kind: .membership, title: "")
                        } label: {
                            Label(store.l("Custom / Scan Barcode"), systemImage: "barcode.viewfinder")
                        }
                    } label: {
                        Label(store.l("Add Pass"), systemImage: "plus.circle.fill")
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .background(store.activeAccent.primary.opacity(0.18), in: .capsule)
                    }
                    Button { showingVault = true } label: {
                        Label(store.l("Open"), systemImage: NotificationAndSecurityService.biometrySystemImage())
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(H2Theme.primaryText)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(H2Theme.primaryText.opacity(0.1), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                }
                if cards.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: "wallet.pass.fill").font(.system(size: 24, weight: .bold))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.l("Keep your passes, points & IDs here"))
                                    .font(.system(.headline, design: .rounded, weight: .heavy))
                                Text(store.l("Tap a brand to add in 1 second"))
                                    .font(.caption)
                                    .opacity(0.85)
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.white)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(VaultPassPreset.all.prefix(5)) { preset in
                                    Button {
                                        H2Haptic.tap()
                                        editingItem = preset.makeVaultItem()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(preset.emoji)
                                            Text(preset.title)
                                                .font(.caption.bold())
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(.white.opacity(0.22), in: Capsule())
                                        .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.34, green: 0.23, blue: 0.85), Color(red: 0.16, green: 0.11, blue: 0.45)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: .rect(cornerRadius: 34, style: .continuous)
                    )
                } else {
                    VaultCards(items: cards, layout: layout) { shown = $0 }
                }
            }
            .padding(.horizontal)
            .onAppear { vault.loadOpenItems() }
            .sheet(item: $editingItem) { VaultItemEditor(item: $0).h2Sheet(store) }
            .sheet(item: $shown) { item in
                VaultItemDetailView(itemId: item.id) { toEdit in
                    shown = nil
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        editingItem = toEdit
                    }
                }
                .h2Sheet(store)
            }
            .sheet(isPresented: $showingVault) { CardVaultView().h2Sheet(store) }
            .sheet(isPresented: $showingStocardPicker) {
                StocardQuickAddSheet { saved in
                    shown = saved
                }
                .h2Sheet(store)
            }
        }
    }
}

// MARK: - Health Card Button & Quick Access

/// One tap to the health card, with no Face ID, so anyone helping can find it.
/// On the lock screen it stays hidden until saved; in unlocked Health/Vault screens `showsAddWhenMissing` lets you set it up in one tap.
struct HealthCardButton: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    var showsAddWhenMissing: Bool = false
    var allowsEditing: Bool = false
    @State private var isShowing = false
    @State private var editingCard: VaultItem?

    var body: some View {
        Group {
            if let card = vault.healthCard {
                Button {
                    H2Haptic.cardPop()
                    isShowing = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "cross.case.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Color(red: 0.86, green: 0.15, blue: 0.2), in: .circle)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(store.l("Health Card"))
                                    .font(.system(.title3, design: .rounded, weight: .heavy))
                                Text(store.l("Emergency Ready"))
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.green.opacity(0.22), in: Capsule())
                                    .foregroundStyle(.green)
                            }
                            Text(store.l("For emergencies. Tap to open."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .padding(12)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .h2HoverLift(cornerRadius: 18, accent: store.activeAccent.primary)
                    .contentShape(.rect)
                }
                .buttonStyle(.h2Press)
                .sheet(isPresented: $isShowing) {
                    VaultItemDetailView(
                        itemId: card.id,
                        onEdit: allowsEditing ? { toEdit in
                            isShowing = false
                            Task {
                                try? await Task.sleep(for: .milliseconds(350))
                                editingCard = toEdit
                            }
                        } : nil
                    )
                    .environmentObject(store)
                }
                .sheet(item: $editingCard) { item in
                    VaultItemEditor(item: item)
                        .environmentObject(store)
                }
            } else if showsAddWhenMissing {
                Button {
                    H2Haptic.cardPop()
                    editingCard = VaultItem(kind: .healthCard, title: VaultItemKind.healthCard.rawValue)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "cross.case.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Color(red: 0.02, green: 0.59, blue: 0.41), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l("Add Health Card"))
                                .font(.system(.headline, design: .rounded, weight: .heavy))
                            Text(store.l("Save your health card number & photo for 1-tap emergency access."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .padding(12)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .h2HoverLift(cornerRadius: 18, accent: store.activeAccent.primary)
                    .contentShape(.rect)
                }
                .buttonStyle(.h2Press)
                .sheet(item: $editingCard) { item in
                    VaultItemEditor(item: item)
                        .environmentObject(store)
                }
            }
        }
        .onAppear { vault.loadOpenItems() }
    }
}

/// Opens the saved Health Card directly (with no Face ID), or launches the Health Card editor if none is saved yet.
struct HealthCardQuickTrigger<LabelContent: View>: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @State private var shownCard: VaultItem?
    @State private var editingCard: VaultItem?
    @ViewBuilder var label: () -> LabelContent

    var body: some View {
        Button {
            H2Haptic.cardPop()
            vault.loadOpenItems()
            if let card = vault.healthCard {
                shownCard = card
            } else {
                editingCard = VaultItem(kind: .healthCard, title: VaultItemKind.healthCard.rawValue)
            }
        } label: {
            label()
        }
        .buttonStyle(.h2Press)
        .onAppear { vault.loadOpenItems() }
        .sheet(item: $shownCard) { card in
            VaultItemDetailView(itemId: card.id) { toEdit in
                shownCard = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    editingCard = toEdit
                }
            }
            .environmentObject(store)
        }
        .sheet(item: $editingCard) { item in
            VaultItemEditor(item: item)
                .environmentObject(store)
        }
    }
}

// MARK: - Card Face

struct VaultCardFace: View {
    let item: VaultItem
    var compact: Bool = false
    /// Passports & IDs only show their picture after the PIN.
    var isRevealed = false

    var body: some View {
        if let photo = Image(vaultData: item.frontImageData), !compact, isRevealed || !item.kind.needsPIN {
            // A cropped ID fills the card edge to edge, like the real one.
            Color.clear.aspectRatio(CardCropper.cardShape, contentMode: .fit)
                .overlay { photo.resizable().scaledToFill() }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white.opacity(0.2)))
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                .accessibilityLabel(item.title.isEmpty ? H2L10n.t(item.kind.rawValue) : item.title)
        } else { drawn }
    }

    private var drawn: some View {
        let ink = item.effectiveTextColor
        return ZStack(alignment: .topLeading) {
            CardArt(item: item)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    if let emoji = item.customEmoji, !emoji.isEmpty {
                        Text(emoji)
                            .font(.system(size: compact ? 24 : 30))
                            .frame(width: compact ? 38 : 46, height: compact ? 38 : 46)
                            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.title.isEmpty ? item.kind.rawValue : item.title)
                                .font(.system(compact ? .title2 : .title, design: .rounded, weight: .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if let badge = item.tierBadge, !badge.isEmpty {
                                Text(badge.uppercased())
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(.white.opacity(0.22), in: Capsule())
                            }
                        }
                        HStack(spacing: 8) {
                            if item.kind.needsPIN {
                                Label(H2L10n.t("PIN"), systemImage: "lock.fill").labelStyle(.titleAndIcon)
                            } else {
                                Text(item.maskedNumber)
                            }
                            if let status = item.expiryStatus { Text(status.text) }
                        }
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .opacity(0.9)
                    }
                    Spacer(minLength: 0)
                    if item.isFavorite { Image(systemName: "star.fill").font(.system(size: 20, weight: .bold)) }
                    Image(systemName: item.barcodeFormat == .none ? CardStyle.icon(item) : item.barcodeFormat == .qr ? "qrcode" : "barcode")
                        .font(.system(size: 24, weight: .bold))
                }
                Spacer(minLength: 0)
                if !compact && (item.kind == .membership || item.kind == .giftCard || item.pointsProgressFraction != nil) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if !item.secondaryValue.isEmpty {
                                Text(item.kind == .membership ? item.secondaryValue : "\(H2L10n.t(item.kind.secondaryLabel ?? "Balance")): \(item.secondaryValue)")
                                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            }
                            Spacer()
                            if let goal = item.pointsGoal, goal > 0 {
                                Text("/ \(goal) pts")
                                    .font(.caption.bold())
                                    .opacity(0.8)
                            }
                        }
                        if let frac = item.pointsProgressFraction {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.22))
                                    Capsule().fill(.white.opacity(0.92))
                                        .frame(width: geo.size.width * frac)
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
            }
            .foregroundStyle(ink)
            .padding(22)
        }
        .frame(height: compact ? 132 : 210)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1))
    }
}

// MARK: - Detail (checkout mode)

struct VaultItemDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    let itemId: UUID
    /// Left out when the card is only being shown, like the health card in an emergency.
    var onEdit: ((VaultItem) -> Void)?

    @State private var showBack = false
    @State private var revealNumber = false
    @State private var paymentSecrets: CardSensitiveDetails?
    @State private var isAuthenticatingPaymentInfo = false
    @State private var copiedField: String?
    @State private var showingDeleteConfirm = false
    @State private var actionError: String?
    @State private var lastGiftCardSpendAmount: Double = 0
    @State private var loggedGiftExpenseFeedback = false
    @State private var redeemedGoalFeedback = false
    @State private var shareCardURL: URL?
    @State private var showingWalletExportSheet = false
    @StateObject private var walletPresenter = AppleWalletPassPresenter()
    /// The driver's licence, passport & ID ask for the documents PIN every time they're opened.
    @State private var enteredPIN = false
    @State private var showingPINSetup = false
    #if canImport(UIKit) && os(iOS)
    @State private var previousBrightness: CGFloat?
    #endif

    private var item: VaultItem? { vault.visibleItems.first(where: { $0.id == itemId }) }
    private var isHeldBack: Bool { item?.kind.needsPIN == true && !enteredPIN }

    private var pinGate: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill").font(.system(size: 40)).foregroundStyle(store.activeAccent.inkHighlight)
            if PINLock.documents.isSet {
                PINUnlockView(lock: .documents, forgotTitle: "Forgot PIN? Use Face ID or Touch ID", onUnlock: { enteredPIN = true }, onForgot: {
                    Task { if await NotificationAndSecurityService.confirmFace(reason: store.l("Choose a new PIN")) { showingPINSetup = true } }
                })
            } else {
                Text(store.l("Your licence, passport & ID open with their own PIN. Choose one now."))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(store.l("Choose a PIN")) { showingPINSetup = true }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccent.primary)
            }
        }
        .padding()
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                if item != nil, isHeldBack {
                    pinGate
                } else if let item {
                    ScrollView {
                        VStack(spacing: 16) {
                            photoOrFace(item)
                            if item.kind.opensFreely || item.kind == .insurance || item.kind == .other {
                                #if os(iOS) && canImport(PassKit)
                                if PKAddPassesViewController.canAddPasses() {
                                    if walletPresenter.signingItemId == item.id {
                                        HStack(spacing: 8) {
                                            ProgressView().controlSize(.small).tint(.white)
                                            Text(store.l("Add to Apple Wallet"))
                                                .font(.subheadline.bold())
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                        .background(.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(Color.white.opacity(0.32), lineWidth: 1)
                                        )
                                        .foregroundStyle(.white)
                                    } else {
                                        AppleWalletAddButton(style: .blackOutline) {
                                            walletPresenter.presentAddToAppleWallet(for: item)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                    }
                                }
                                #endif
                            }
                            if item.kind == .membership {
                                membershipPointsPanel(item)
                            }
                            if item.kind == .giftCard {
                                giftCardSpendPanel(item)
                            }
                            if let onEdit {
                                Button {
                                    H2Haptic.tap()
                                    onEdit(item)
                                } label: {
                                    Label(store.l("Customize Pass & Edit Details"), systemImage: "paintpalette.fill")
                                        .font(.caption.bold())
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                                .buttonStyle(.h2Press)
                            }
                            let isPinned = item.isFavorite || SecureVaultStore.pinnedOpenPassIDs().contains(item.id)
                            HStack(spacing: 8) {
                                Button {
                                    H2Haptic.doubleTap()
                                    if item.kind.opensFreely && !vault.isUnlocked {
                                        _ = vault.togglePinForOpenPass(id: item.id)
                                    } else {
                                        var copy = item
                                        copy.isFavorite.toggle()
                                        change { try vault.upsert(copy) }
                                    }
                                } label: {
                                    Label(
                                        store.l(isPinned ? "Pinned to Watch & Widgets" : "Pin to Watch & Widgets"),
                                        systemImage: isPinned ? "star.fill" : "star"
                                    )
                                    .font(.caption.bold())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 10)
                                    .background(isPinned ? Color.yellow.opacity(0.2) : H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(isPinned ? .yellow : H2Theme.primaryText)
                                }
                                .buttonStyle(.h2Press)

                                #if canImport(UIKit) && os(iOS)
                                if item.kind.opensFreely && item.kind != .healthCard, let shareCardURL {
                                    ShareLink(item: shareCardURL, preview: SharePreview(item.title)) {
                                        Label(store.l("Share Card"), systemImage: "square.and.arrow.up")
                                            .font(.caption.bold())
                                            .lineLimit(1)
                                            .padding(.vertical, 10)
                                            .padding(.horizontal, 14)
                                            .background(store.activeAccent.primary.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                    }
                                    .buttonStyle(.h2Press)
                                    .simultaneousGesture(TapGesture().onEnded { H2Haptic.tap() })
                                }
                                #endif
                            }
                            if let cg = VaultBarcodeService.image(for: item.barcodeValue, format: item.barcodeFormat) {
                                VStack(spacing: 8) {
                                    #if canImport(UIKit) && os(iOS)
                                    Label(store.l("Max Brightness Active for Scanner"), systemImage: "sun.max.fill")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.yellow, in: Capsule())
                                    #endif
                                    Image(decorative: cg, scale: 1)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: item.barcodeFormat == .qr || item.barcodeFormat == .aztec ? 240 : 130)
                                        .padding(18)
                                        .background(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    Text(item.barcodeValue)
                                        .font(.system(.footnote, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                }
                            }
                            fields(item)
                        }
                        .padding()
                    }
                } else {
                    ContentUnavailableView("Locked", systemImage: "lock.fill", description: Text("Unlock the vault to view this card."))
                }
            }
            .navigationTitle(item?.title ?? "Card")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if let item, let onEdit, !isHeldBack {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            if item.kind.needsPIN {
                                Button { showingPINSetup = true } label: { Label(store.l("Change PIN"), systemImage: "lock.rotation") }
                            }
                            Button { onEdit(item) } label: { Label("Edit", systemImage: "pencil") }
                            if item.kind.opensFreely || item.kind == .insurance || item.kind == .other {
                                Button {
                                    showingWalletExportSheet = true
                                } label: {
                                    Label(store.l("Export & Wallet Options"), systemImage: "wallet.pass")
                                }
                            }
                            Button {
                                var copy = item
                                copy.isFavorite.toggle()
                                change { try vault.upsert(copy) }
                            } label: { Label(item.isFavorite ? "Unfavourite" : "Favourite", systemImage: "star") }
                            Button(role: .destructive) { showingDeleteConfirm = true } label: { Label("Delete", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle") }
                    }
                }
            }
            .sheet(isPresented: $showingPINSetup) {
                PINSetupSheet(lock: .documents, title: "Licence, passport & ID PIN") { enteredPIN = true }
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingWalletExportSheet) {
                if let item {
                    WalletPassExportSheet(item: item, passImageURL: shareCardURL)
                        .h2Sheet(store)
                }
            }
            .appleWalletPresenter(walletPresenter)
            .confirmationDialog("Delete this card?", isPresented: $showingDeleteConfirm, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    H2Haptic.warning()
                    change {
                        try vault.delete(id: itemId)
                        dismiss()
                    }
                }
            } message: {
                Text("It's removed from this iPhone permanently.")
            }
            .alert("Vault Error", isPresented: Binding(
                get: { actionError != nil },
                set: { if !$0 { actionError = nil } }
            )) {
                Button("OK", role: .cancel) { actionError = nil }
            } message: {
                Text(actionError ?? "")
            }
            #if canImport(UIKit) && os(iOS)
            .onAppear {
                vault.recordUse(id: itemId)
                // Max brightness & keep screen awake so till scanners always succeed.
                if item?.barcodeFormat != VaultBarcodeFormat.none {
                    previousBrightness = currentScreen?.brightness
                    currentScreen?.brightness = 1.0
                    UIApplication.shared.isIdleTimerDisabled = true
                }
                if let item {
                    shareCardURL = renderShareCardURL(for: item)
                }
            }
            .onChange(of: item?.updatedAt) { _, _ in
                if let item {
                    shareCardURL = renderShareCardURL(for: item)
                }
            }
            .onDisappear {
                if let previousBrightness { currentScreen?.brightness = previousBrightness }
                UIApplication.shared.isIdleTimerDisabled = false
                revealNumber = false
                paymentSecrets = nil
            }
            #else
            .onAppear {
                vault.recordUse(id: itemId)
            }
            .onDisappear {
                revealNumber = false
                paymentSecrets = nil
            }
            #endif
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    #if canImport(UIKit) && os(iOS)
                    UIApplication.shared.isIdleTimerDisabled = false
                    #endif
                    revealNumber = false
                    paymentSecrets = nil
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    #if canImport(UIKit) && os(iOS)
    private var currentScreen: UIScreen? {
        (UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene)?.screen
    }

    private func renderShareCardURL(for item: VaultItem) -> URL? {
        guard item.kind.opensFreely && item.kind != .healthCard else { return nil }
        let content = VStack(spacing: 14) {
            VaultCardFace(item: item, compact: false, isRevealed: true)
            if let cg = VaultBarcodeService.image(for: item.barcodeValue, format: item.barcodeFormat) {
                VStack(spacing: 6) {
                    Image(decorative: cg, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: item.barcodeFormat == .qr || item.barcodeFormat == .aztec ? 180 : 100)
                    Text(item.barcodeValue)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.black.opacity(0.75))
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(18)
        .frame(width: 390)
        .background(Color(red: 0.06, green: 0.05, blue: 0.11))

        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        guard let png = renderer.uiImage?.pngData() else { return nil }
        let safeName = item.title
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName.isEmpty ? "Pass" : safeName)-pass.png")
        try? png.write(to: url)
        return url
    }
    #endif

    /// A pass can be looked at without Face ID, but not changed.
    private func change(_ action: @escaping () throws -> Void) {
        Task {
            if !vault.isUnlocked { guard await vault.unlock() else { return } }
            do { try action() } catch { actionError = error.localizedDescription }
        }
    }

    private func membershipPointsPanel(_ item: VaultItem) -> some View {
        let currentPts = item.pointsNumericBalance ?? 0
        let estCash = VaultPointsValuation.estimatedCashValue(for: item)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Points & Rewards Tracker"), systemImage: "star.circle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.yellow)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.secondaryValue.isEmpty ? "0 pts" : item.secondaryValue)
                        .font(.headline.bold().monospacedDigit())
                        .foregroundStyle(H2Theme.primaryText)
                    if estCash >= 0.5 {
                        Text("≈ \(store.money(estCash)) \(store.l("est. value"))")
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(.green)
                    }
                }
            }
            if let goal = item.pointsGoal, goal > 0 {
                let frac = min(max(Double(currentPts) / Double(goal), 0), 1)
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: frac)
                        .tint(currentPts >= goal ? .green : .yellow)
                    Text("\(currentPts) / \(goal) pts (\(Int((frac * 100).rounded()))%)")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                    if currentPts >= goal {
                        HStack(spacing: 8) {
                            Label(store.l("Goal Reached! 🎉"), systemImage: "sparkles")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                            Spacer()
                            Button(store.l("Redeem Goal")) {
                                H2Haptic.success()
                                change {
                                    if try vault.redeemMembershipGoal(id: item.id) {
                                        redeemedGoalFeedback = true
                                    }
                                }
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.green.opacity(0.22), in: Capsule())
                            .foregroundStyle(.green)
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            if redeemedGoalFeedback {
                Label(store.l("Goal Redeemed"), systemImage: "checkmark.circle.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.green)
            }
            HStack(spacing: 8) {
                ForEach([("−250", -250), ("+50", 50), ("+250", 250), ("+1,000", 1000)], id: \.0) { label, delta in
                    Button(label) {
                        H2Haptic.tap()
                        change { try vault.adjustMembershipPoints(id: item.id, delta: delta) }
                    }
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(delta < 0 ? Color.red.opacity(0.16) : Color.yellow.opacity(0.18), in: Capsule())
                    .foregroundStyle(delta < 0 ? .red : .yellow)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func giftCardSpendPanel(_ item: VaultItem) -> some View {
        let balance = SecureVaultStore.parseCurrencyBalance(from: item.secondaryValue) ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(store.l("Gift Card Balance"), systemImage: "giftcard.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.mint)
                Spacer()
                Text(store.money(balance))
                    .font(.headline.bold().monospacedDigit())
                    .foregroundStyle(H2Theme.primaryText)
            }
            HStack(spacing: 8) {
                ForEach([("−$5", -5.0), ("−$10", -10.0), ("−$25", -25.0), ("+$25", 25.0)], id: \.0) { label, delta in
                    Button(label) {
                        H2Haptic.tap()
                        change {
                            _ = try vault.adjustGiftCardBalance(id: item.id, delta: delta)
                            if delta < 0 {
                                lastGiftCardSpendAmount = abs(delta)
                                loggedGiftExpenseFeedback = false
                            }
                        }
                    }
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(delta < 0 ? Color.orange.opacity(0.18) : Color.mint.opacity(0.18), in: Capsule())
                    .foregroundStyle(delta < 0 ? .orange : .mint)
                    .buttonStyle(.plain)
                }
            }
            if lastGiftCardSpendAmount > 0 {
                Button {
                    let catId = store.suggestedCategory(forTitle: item.title)?.id ?? store.categories.first?.id ?? UUID()
                    let tx = AppTransaction(
                        title: "\(item.title) \(store.l("Gift Card"))",
                        amount: lastGiftCardSpendAmount,
                        type: .expense,
                        categoryId: catId,
                        notes: store.l("Logged from Vault Gift Card"),
                        paymentMethod: .card
                    )
                    store.addTransaction(tx)
                    lastGiftCardSpendAmount = 0
                    loggedGiftExpenseFeedback = true
                    H2Haptic.success()
                } label: {
                    Label("\(store.l("Log as Expense")) (\(store.money(lastGiftCardSpendAmount)))", systemImage: "plus.circle.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(store.activeAccent.primary.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)
            } else if loggedGiftExpenseFeedback {
                Label(store.l("Expense Logged"), systemImage: "checkmark.circle.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    @ViewBuilder
    private func photoOrFace(_ item: VaultItem) -> some View {
        let hasPhotos = item.frontImageData != nil || item.backImageData != nil
        if hasPhotos {
            VStack(spacing: 8) {
                let data = showBack ? (item.backImageData ?? item.frontImageData) : (item.frontImageData ?? item.backImageData)
                if let image = Image(vaultData: data) {
                    image.resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onTapGesture { withAnimation { showBack.toggle() } }
                }
                if item.frontImageData != nil && item.backImageData != nil {
                    Picker("Side", selection: $showBack) {
                        Text("Front").tag(false)
                        Text("Back").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
            }
        } else {
            VaultCardFace(item: item, isRevealed: true)
        }
    }

    private func fields(_ item: VaultItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !item.number.isEmpty || (item.kind.isPaymentCard && CardSecretVault.hasSecrets(for: item.id)) {
                if item.kind == .healthCard {
                    fieldRow(item.kind.numberLabel, value: item.number, copyValue: item.number)
                } else {
                    let fullDisplay = (revealNumber ? (paymentSecrets?.formattedCardNumber.isEmpty == false ? paymentSecrets?.formattedCardNumber : item.number) : nil)
                    let displayVal = fullDisplay ?? item.maskedNumber
                    let copyVal = revealNumber ? (paymentSecrets?.fullNumber.isEmpty == false ? paymentSecrets?.fullNumber : item.number) : nil
                    fieldRow(
                        item.kind.isPaymentCard ? store.l("Card Number") : item.kind.numberLabel,
                        value: displayVal,
                        copyValue: copyVal,
                        trailing: AnyView(
                            Button {
                                if revealNumber {
                                    revealNumber = false
                                    paymentSecrets = nil
                                } else {
                                    Task {
                                        guard !isAuthenticatingPaymentInfo else { return }
                                        isAuthenticatingPaymentInfo = true
                                        defer { isAuthenticatingPaymentInfo = false }
                                        let outcome = await NotificationAndSecurityService.authenticateDetailed(
                                            reason: store.l("Verify with Face ID to view sensitive card information")
                                        )
                                        if outcome.succeeded {
                                            paymentSecrets = CardSecretVault.load(for: item.id)
                                            revealNumber = true
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: revealNumber ? "eye.slash" : NotificationAndSecurityService.biometrySystemImage())
                            }
                            .disabled(isAuthenticatingPaymentInfo)
                        )
                    )
                    if revealNumber, let sec = paymentSecrets {
                        if !sec.formattedExpiry.isEmpty { fieldRow(store.l("Expiration"), value: sec.formattedExpiry, copyValue: sec.formattedExpiry) }
                        if !sec.cvv.isEmpty { fieldRow(store.l("CVV / Security Code"), value: sec.cvv, copyValue: sec.cvv) }
                        if !sec.pin.isEmpty { fieldRow(store.l("PIN"), value: sec.pin, copyValue: sec.pin) }
                        if !sec.billingPostalCode.isEmpty { fieldRow(store.l("Billing Postal / ZIP"), value: sec.billingPostalCode, copyValue: sec.billingPostalCode) }
                        if !sec.supportPhone.isEmpty { fieldRow(store.l("Support Phone"), value: sec.supportPhone, copyValue: sec.supportPhone) }
                    }
                }
            }
            if let label = item.kind.secondaryLabel, !item.secondaryValue.isEmpty {
                fieldRow(label, value: item.secondaryValue, copyValue: item.secondaryValue)
            }
            if !item.holderName.isEmpty { fieldRow("Name", value: item.holderName, copyValue: item.holderName) }
            if !item.issuer.isEmpty { fieldRow("Issuer", value: item.issuer, copyValue: item.issuer) }
            if let issued = item.issueDate { fieldRow("Issued", value: issued.formatted(date: .long, time: .omitted), copyValue: nil) }
            if let expiry = item.expiryDate { fieldRow("Expires", value: expiry.formatted(date: .long, time: .omitted), copyValue: nil) }
            if !item.linkedPlaces.isEmpty { fieldRow("Suggested at", value: item.linkedPlaces.joined(separator: ", "), copyValue: nil) }
            if !item.notes.isEmpty { fieldRow("Notes", value: item.notes, copyValue: item.notes) }
        }
        .padding(.horizontal, 14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }

    private func fieldRow(_ label: String, value: String, copyValue: String?, trailing: AnyView? = nil) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(H2Theme.primaryText)
            }
            Spacer()
            if let trailing { trailing }
            if let copyValue {
                Button {
                    #if canImport(UIKit) && !os(tvOS)
                    // Expires from the clipboard after 60 seconds so IDs don't linger.
                    UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: copyValue]], options: [.expirationDate: Date().addingTimeInterval(60), .localOnly: true])
                    #endif
                    copiedField = label
                } label: {
                    Image(systemName: copiedField == label ? "checkmark" : "doc.on.doc")
                }
            }
        }
        .padding(.vertical, 10)
    }
}

// MARK: - Editor

struct VaultItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared

    @State var item: VaultItem
    @State private var frontPick: PhotosPickerItem?
    @State private var backPick: PhotosPickerItem?
    @State private var hasIssueDate = false
    @State private var hasExpiry = false
    @State private var newPlace = ""
    @State private var scanMessage: String?
    @State private var cameraTarget: CameraTarget?
    @State private var showingLiveScanner = false
    @State private var cropping: Cropping?
    private struct Cropping: Identifiable { let id = UUID(); let photo: Data; let isFront: Bool }
    @State private var isSaving = false
    @State private var saveError: String?
    @State private var fullCardDigits = ""
    @State private var cardExpiryMM = ""
    @State private var cardExpiryYY = ""
    @State private var cardCVV = ""
    @State private var cardPIN = ""
    @State private var cardBillingPostal = ""
    @State private var cardSupportPhone = ""
    /// Captured up front so the title doesn't flip to "New Card" if the vault locks mid-edit.
    private let isExistingItem: Bool

    enum CameraTarget: String, Identifiable { case front, back; var id: String { rawValue } }

    init(item: VaultItem) {
        _item = State(initialValue: item)
        _hasIssueDate = State(initialValue: item.issueDate != nil)
        _hasExpiry = State(initialValue: item.expiryDate != nil)
        let saved = CardSecretVault.load(for: item.id)
        _fullCardDigits = State(initialValue: saved?.fullNumber ?? "")
        _cardExpiryMM = State(initialValue: saved?.expiryMonth.map { String(format: "%02d", $0) } ?? "")
        _cardExpiryYY = State(initialValue: saved?.expiryYear.map { String($0) } ?? "")
        _cardCVV = State(initialValue: saved?.cvv ?? "")
        _cardPIN = State(initialValue: saved?.pin ?? "")
        _cardBillingPostal = State(initialValue: saved?.billingPostalCode ?? "")
        _cardSupportPhone = State(initialValue: saved?.supportPhone ?? "")
        isExistingItem = SecureVaultStore.shared.visibleItems.contains(where: { $0.id == item.id })
    }

    var body: some View {
        NavigationStack {
            Form {
                if !vault.isUnlocked {
                    lockedBanner
                }

                Section {
                    VaultCardFace(item: item, compact: false)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Card") {
                    Picker("Type", selection: $item.kind) {
                        ForEach(VaultItemKind.allCases) { Label($0.rawValue, systemImage: $0.icon).tag($0) }
                    }
                    TextField("Name (e.g. Scene+, Ontario Licence)", text: $item.title)
                    TextField("Issuer (e.g. Cineplex, ServiceOntario)", text: $item.issuer)
                    TextField("Name on card", text: $item.holderName)
                        .textContentType(.name)
                    TextField(H2L10n.t(item.kind.numberLabel), text: $item.number)
                        .autocorrectionDisabled()
                        .onChange(of: item.number) { _, value in
                            // Payment cards: never store more than the last 4 digits (and never a CVV).
                            if item.kind.isPaymentCard {
                                let digits = value.filter(\.isNumber)
                                if digits.count > 4 || digits != value { item.number = String(digits.suffix(4)) }
                            }
                        }
                    if let secondary = item.kind.secondaryLabel {
                        TextField(H2L10n.t(secondary), text: $item.secondaryValue)
                    }
                    if item.kind.isPaymentCard {
                        TextField(store.l("Full Card Number (stored in Keychain)"), text: $fullCardDigits)
                            .h2DecimalKeyboard()
                            .autocorrectionDisabled()
                            .onChange(of: fullCardDigits) { _, digits in
                                let clean = digits.filter(\.isNumber)
                                if clean.count >= 4 {
                                    item.number = String(clean.suffix(4))
                                }
                            }
                        HStack(spacing: 10) {
                            TextField(store.l("Exp MM"), text: $cardExpiryMM)
                                .h2DecimalKeyboard()
                            Text("/")
                            TextField(store.l("YY"), text: $cardExpiryYY)
                                .h2DecimalKeyboard()
                        }
                        HStack(spacing: 10) {
                            SecureField(store.l("CVV"), text: $cardCVV)
                                .h2DecimalKeyboard()
                            SecureField(store.l("PIN"), text: $cardPIN)
                                .h2DecimalKeyboard()
                        }
                        TextField(store.l("Billing Postal / ZIP"), text: $cardBillingPostal)
                            .h2Autocap(.characters)
                        TextField(store.l("Support Phone"), text: $cardSupportPhone)
                            .h2DecimalKeyboard()
                        Text(store.l("Full card number, CVV & PIN stay on-device in Apple Keychain and require Face ID to reveal."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Dates") {
                    Toggle("Issue date", isOn: $hasIssueDate)
                    if hasIssueDate {
                        DatePicker("Issued", selection: Binding(get: { item.issueDate ?? Date() }, set: { item.issueDate = $0 }), displayedComponents: .date)
                    }
                    Toggle("Expiry date", isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker("Expires", selection: Binding(get: { item.expiryDate ?? Date() }, set: { item.expiryDate = $0 }), displayedComponents: .date)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    photoRow(title: "Front photo", data: item.frontImageData, pick: $frontPick, target: .front) { item.frontImageData = nil }
                    photoRow(title: "Back photo", data: item.backImageData, pick: $backPick, target: .back) { item.backImageData = nil }
                } header: {
                    Text("Photos")
                } footer: {
                    Text("Barcodes and QR codes in your photos are detected automatically.")
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section("Barcode / QR") {
                    Picker("Format", selection: $item.barcodeFormat) {
                        ForEach(VaultBarcodeFormat.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if item.barcodeFormat != .none {
                        TextField("Barcode value", text: $item.barcodeValue)
                            .autocorrectionDisabled()
                            .font(.system(.body, design: .monospaced))
                        if let cg = VaultBarcodeService.image(for: item.barcodeValue, format: item.barcodeFormat) {
                            Image(decorative: cg, scale: 1).interpolation(.none).resizable().scaledToFit()
                                .frame(maxHeight: 120).padding(8).background(.white)
                        } else if !item.barcodeValue.isEmpty {
                            Text("That number doesn't fit this kind of code. Check it, or pick another format.").font(.caption).foregroundStyle(H2Theme.notice)
                        }
                    }
                    #if canImport(VisionKit) && os(iOS)
                    if DataScannerViewController.isSupported {
                        Button {
                            Task {
                                // Opening it without permission would only show a black screen.
                                if await AVCaptureDevice.requestAccess(for: .video), DataScannerViewController.isAvailable { showingLiveScanner = true }
                                else { scanMessage = "The camera is off for BUDget. Turn it on in iPhone Settings → Apps → BUDget." }
                            }
                        } label: {
                            Label("Scan barcode with camera", systemImage: "barcode.viewfinder")
                        }
                    }
                    #endif
                    if let scanMessage {
                        Text(scanMessage).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    ForEach(item.linkedPlaces, id: \.self) { place in
                        Label(place, systemImage: "mappin.circle.fill")
                    }
                    .onDelete { item.linkedPlaces.remove(atOffsets: $0) }
                    HStack {
                        TextField("Add place (e.g. Rec Room)", text: $newPlace)
                        Button("Add") {
                            let trimmed = newPlace.trimmingCharacters(in: .whitespaces)
                            if !trimmed.isEmpty && !item.linkedPlaces.contains(trimmed) { item.linkedPlaces.append(trimmed) }
                            newPlace = ""
                        }
                        .disabled(newPlace.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    let presets = VaultPlacePresets.suggestions(for: item.title + " " + item.issuer).filter { !item.linkedPlaces.contains($0) }
                    if !presets.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(presets, id: \.self) { preset in
                                    Button("+ \(preset)") { item.linkedPlaces.append(preset) }
                                        .font(.caption.weight(.bold))
                                        .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Suggest this card near…")
                } footer: {
                    Text("Once you've been at one of these places for 2 to 3 minutes, BUDget reminds you to use this card.")
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(CardDesignPreset.presets) { preset in
                                let selected = item.colorHex.uppercased() == preset.startHex && (item.secondaryColorHex ?? "").uppercased() == preset.endHex && item.finishStyle == preset.finish
                                Button {
                                    H2Haptic.tap()
                                    withAnimation(.snappy) {
                                        item.colorHex = preset.startHex
                                        item.secondaryColorHex = preset.endHex
                                        item.finishStyle = preset.finish
                                        item.textColorHex = preset.textHex
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(LinearGradient(
                                                colors: [Color(hex: preset.startHex) ?? .purple, Color(hex: preset.endHex) ?? .black],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ))
                                            .frame(width: 58, height: 36)
                                            .overlay {
                                                if selected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.caption.bold())
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                        Text(store.l(preset.name))
                                            .font(.caption2.bold())
                                            .foregroundStyle(selected ? store.activeAccent.inkHighlight : .secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    ColorPicker("Primary colour", selection: Binding(
                        get: { Color(hex: item.colorHex) ?? .gray },
                        set: {
                            item.colorHex = $0.toHex() ?? item.colorHex
                            if item.secondaryColorHex == nil {
                                item.secondaryColorHex = ($0.mix(with: .black, by: 0.35)).toHex()
                            }
                        }
                    ), supportsOpacity: false)

                    ColorPicker("Gradient end colour", selection: Binding(
                        get: {
                            if let sec = item.secondaryColorHex, let c = Color(hex: sec) { return c }
                            return (Color(hex: item.colorHex) ?? .gray).mix(with: .black, by: 0.3)
                        },
                        set: { item.secondaryColorHex = $0.toHex() }
                    ), supportsOpacity: false)

                    Picker(store.l("Card Finish"), selection: $item.finishStyle) {
                        ForEach(CardVisualFinish.allCases) { finish in
                            Label(store.l(finish.rawValue), systemImage: finish.icon).tag(finish)
                        }
                    }

                    HStack(spacing: 8) {
                        Text(store.l("Text Ink"))
                        Spacer()
                        ForEach([
                            ("White", "FFFFFF"),
                            ("Gold", "FDE68A"),
                            ("Mint", "A7F3D0"),
                            ("Dark", "0F172A")
                        ], id: \.1) { name, hex in
                            let selected = (item.textColorHex ?? "FFFFFF").uppercased() == hex
                            Button {
                                item.textColorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex) ?? .white)
                                    .frame(width: 24, height: 24)
                                    .overlay(Circle().stroke(selected ? store.activeAccent.inkHighlight : .gray.opacity(0.5), lineWidth: selected ? 2.5 : 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(store.l(name))
                        }
                    }

                    TextField(store.l("Tier / Seat / Pass Badge (e.g. Gold VIP, Gate 4)"), text: Binding(
                        get: { item.tierBadge ?? "" },
                        set: { item.tierBadge = $0.trimmingCharacters(in: .newlines).isEmpty ? nil : $0 }
                    ))
                    .h2Autocap(.characters)

                    if item.kind == .membership {
                        TextField(store.l("Reward Points Goal (e.g. 10000)"), text: Binding(
                            get: { item.pointsGoal.map(String.init) ?? "" },
                            set: { item.pointsGoal = Int($0.filter(\.isNumber)) }
                        ))
                        .h2DecimalKeyboard()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(store.l("Custom Icon / Emoji"))
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Spacer()
                            if item.customIcon != nil || item.customEmoji != nil {
                                Button(store.l("Reset")) {
                                    item.customIcon = nil
                                    item.customEmoji = nil
                                }
                                .font(.caption.bold())
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(CardDesignPreset.emojiChoices, id: \.self) { emoji in
                                    let selected = item.customEmoji == emoji
                                    Button {
                                        item.customEmoji = selected ? nil : emoji
                                        if item.customEmoji != nil { item.customIcon = nil }
                                    } label: {
                                        Text(emoji)
                                            .font(.title3)
                                            .frame(width: 36, height: 36)
                                            .background(selected ? store.activeAccent.primary.opacity(0.35) : H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(CardDesignPreset.symbolChoices, id: \.self) { sym in
                                    let selected = item.customIcon == sym && item.customEmoji == nil
                                    Button {
                                        item.customIcon = selected ? nil : sym
                                        item.customEmoji = nil
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(selected ? .white : .secondary)
                                            .frame(width: 36, height: 36)
                                            .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    Toggle("Favourite", isOn: $item.isFavorite)
                    TextField("Notes", text: $item.notes, axis: .vertical)
                } header: {
                    Text(store.l("Customize Pass & Card Look"))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(isExistingItem ? "Edit Card" : "New Card")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(vault.isUnlocked ? "Save" : "Unlock & Save") {
                        Task { await save() }
                    }
                    .fontWeight(.bold)
                    .disabled(isSaving)
                }
            }
            .onChange(of: item) { _, _ in
                // Editing counts as activity so the 5-minute auto-lock doesn't fire mid-form.
                vault.noteActivity()
            }
            .alert("Couldn't Save", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
            .onChange(of: frontPick) { _, pick in Task { await load(pick, isFront: true) } }
            .onChange(of: backPick) { _, pick in Task { await load(pick, isFront: false) } }
            #if canImport(UIKit) && os(iOS)
            .fullScreenCover(item: $cameraTarget) { target in
                Group {
                    // The document camera finds & straightens the card by itself.
                    if PaperScanner.isAvailable {
                        PaperScanner { pages in
                            cameraTarget = nil
                            if let page = pages.first { H2Haptic.success(); Task { await ingestPhoto(page, isFront: target == .front) } }
                        }
                    } else {
                        CameraCaptureView { data in Task { await ingestPhoto(data, isFront: target == .front) } }
                    }
                }
                .ignoresSafeArea()
            }
            #endif
            .sheet(item: $cropping) { crop in
                CropView(photo: crop.photo) { data in Task { await ingestPhoto(data, isFront: crop.isFront) } }.h2Sheet(store)
            }
            #if canImport(VisionKit) && os(iOS)
            .sheet(isPresented: $showingLiveScanner) {
                NavigationStack {
                    LiveBarcodeScannerView { value, format in
                        item.barcodeValue = value
                        item.barcodeFormat = format
                        scanMessage = "Scanned \(format.rawValue)."
                        showingLiveScanner = false
                    }
                    .ignoresSafeArea()
                    .navigationTitle("Point at the code")
                    .h2InlineNavigationTitle()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingLiveScanner = false } } }
                }
            }
            #endif
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var lockedBanner: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Vault locked", systemImage: "lock.fill")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                Text("Your changes are kept on this screen only and haven't been saved. Unlock to save them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    Task { _ = await vault.unlock() }
                } label: {
                    Label("Unlock with \(NotificationAndSecurityService.biometryDisplayName())", systemImage: "lock.open.fill")
                        .font(.subheadline.weight(.bold))
                }
                .buttonStyle(.borderless)
                .disabled(isSaving)
            }
        }
        .listRowBackground(Color.orange.opacity(0.18))
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }

        // The draft stays in memory if the vault locked while editing; unlock first, then save it.
        if !vault.isUnlocked {
            guard await vault.unlock() else {
                saveError = "The vault is still locked, so nothing was saved. Your changes are still here — try again."
                return
            }
        }

        var toSave = item
        if !hasIssueDate { toSave.issueDate = nil }
        if !hasExpiry { toSave.expiryDate = nil }
        if toSave.title.trimmingCharacters(in: .whitespaces).isEmpty { toSave.title = toSave.kind.rawValue }

        do {
            try vault.upsert(toSave)
            if toSave.kind.isPaymentCard {
                let sec = CardSensitiveDetails(
                    cardholderName: toSave.holderName,
                    fullNumber: fullCardDigits.filter(\.isNumber),
                    expiryMonth: Int(cardExpiryMM.filter(\.isNumber)).flatMap { (1...12).contains($0) ? $0 : nil },
                    expiryYear: Int(cardExpiryYY.filter(\.isNumber)),
                    cvv: cardCVV.filter(\.isNumber),
                    pin: cardPIN.filter(\.isNumber),
                    billingPostalCode: cardBillingPostal.trimmingCharacters(in: .whitespacesAndNewlines),
                    supportPhone: cardSupportPhone.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                CardSecretVault.save(sec, for: toSave.id)
            }
            Task { await NearbyCardService.shared.refresh() }
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func photoRow(title: String, data: Data?, pick: Binding<PhotosPickerItem?>, target: CameraTarget, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            if let image = Image(vaultData: data) {
                image.resizable().scaledToFill().frame(width: 64, height: 42).clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                RoundedRectangle(cornerRadius: 6).fill(H2Theme.obsidianElevated).frame(width: 64, height: 42)
                    .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
            }
            Text(H2L10n.t(title))
            Spacer()
            #if canImport(UIKit) && os(iOS)
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { cameraTarget = target } label: { Image(systemName: "camera.fill") }
                    .buttonStyle(.borderless)
            }
            #endif
            PhotosPicker(selection: pick, matching: .images) { Image(systemName: "photo.on.rectangle") }
                .buttonStyle(.borderless)
            if let data {
                Button { cropping = Cropping(photo: data, isFront: target == .front) } label: { Image(systemName: "crop") }
                    .buttonStyle(.borderless).accessibilityLabel(H2L10n.t("Crop"))
                Button(role: .destructive, action: remove) { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
            }
        }
    }

    private func load(_ pick: PhotosPickerItem?, isFront: Bool) async {
        guard let pick, let data = try? await pick.loadTransferable(type: Data.self) else { return }
        cropping = Cropping(photo: VaultBarcodeService.compressedPhoto(data, maxDimension: 2400) ?? data, isFront: isFront)
    }

    private func ingestPhoto(_ data: Data, isFront: Bool) async {
        let compressed = VaultBarcodeService.compressedPhoto(data) ?? data
        if isFront { item.frontImageData = compressed } else { item.backImageData = compressed }
        if item.barcodeValue.isEmpty, let found = await VaultBarcodeService.detectBarcode(in: data) {
            item.barcodeValue = found.value
            item.barcodeFormat = found.format
            scanMessage = "Found a \(found.format.rawValue) in your photo."
        } else if item.barcodeValue.isEmpty {
            scanMessage = "No code found in that photo. Try a closer, brighter one, or scan it with the camera."
        }
    }
}

// MARK: - Camera & Live Scanner (iOS)

#if canImport(UIKit) && os(iOS)
struct CameraCaptureView: UIViewControllerRepresentable {
    var onCapture: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraCaptureView
        init(_ parent: CameraCaptureView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                parent.onCapture(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
#endif

#if canImport(VisionKit) && os(iOS)
struct LiveBarcodeScannerView: UIViewControllerRepresentable {
    var onFound: (String, VaultBarcodeFormat) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .accurate,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    /// Scanning can only start once the camera view is on screen.
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        Task { if !controller.isScanning, !context.coordinator.didFind { try? controller.startScanning() } }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) { controller.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onFound: (String, VaultBarcodeFormat) -> Void
        private(set) var didFind = false
        init(onFound: @escaping (String, VaultBarcodeFormat) -> Void) { self.onFound = onFound }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !didFind else { return }
            for item in addedItems {
                if case let .barcode(barcode) = item, let value = barcode.payloadStringValue {
                    didFind = true
                    dataScanner.stopScanning()
                    onFound(value, VaultBarcodeService.format(for: barcode.observation.symbology, value: value))
                    return
                }
            }
        }
    }
}
#endif

// MARK: - Credit Health

struct CreditScoreEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var score: Int
    var bureau: String
    var date: Date
}

/// Utilization, due dates and interest cost across Wallet credit cards, plus a private credit score log.
struct CreditHealthPanel: View {
    @EnvironmentObject var store: AppDataStore
    @AppStorage("h2_credit_scores_v1") private var scoresData: Data = Data()
    @State private var newScore = ""
    @State private var bureau = "Equifax"

    private var scores: [CreditScoreEntry] {
        (try? JSONDecoder().decode([CreditScoreEntry].self, from: scoresData)) ?? []
    }

    private var creditCards: [WalletCard] { store.cards.filter(\.isCredit) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("CREDIT HEALTH", systemImage: "gauge.with.dots.needle.67percent")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)

            if creditCards.isEmpty {
                Text("Add credit cards in Wallet → Cards to see utilization, due dates and interest cost here.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                let limit = creditCards.reduce(0) { $0 + $1.creditLimit }
                let balance = creditCards.reduce(0) { $0 + $1.currentBalance }
                let utilization = limit > 0 ? balance / limit : 0
                let monthlyInterest = creditCards.reduce(0) { $0 + $1.currentBalance * $1.apr / 100 / 12 }
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(Int((utilization * 100).rounded()))% used")
                            .font(.system(.title3, design: .rounded, weight: .heavy))
                            .foregroundStyle(utilization > 0.3 ? .orange : .green)
                        Text("\(balance.formattedCurrency(privacyHidden: store.isPrivacyMode)) of \(limit.formattedCurrency(privacyHidden: store.isPrivacyMode))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("~\(monthlyInterest.formattedCurrency(privacyHidden: store.isPrivacyMode))/mo")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                        Text("interest if unpaid").font(.caption).foregroundStyle(.secondary)
                    }
                }
                ProgressView(value: min(utilization, 1)).tint(utilization > 0.3 ? .orange : .green)
                Text(utilization > 0.3
                     ? "Keeping utilization under 30% usually helps your score. Paying \(max(0, balance - limit * 0.3).formattedCurrency(privacyHidden: store.isPrivacyMode)) gets you there."
                     : "Under 30% utilization — nice.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(creditCards) { card in
                    HStack {
                        Text("\(card.nickname) ••\(card.last4)").font(.caption.weight(.semibold))
                        Spacer()
                        Text("\(Int((card.utilization * 100).rounded()))% • due day \(card.dueDayOfMonth) • \(String(format: "%.2f", card.apr))% APR")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Divider().overlay(H2Theme.subtleStroke)

            HStack {
                TextField("Credit score", text: $newScore)
                    .h2DecimalKeyboard()
                    .frame(maxWidth: 110)
                Picker("Bureau", selection: $bureau) {
                    Text("Equifax").tag("Equifax")
                    Text("TransUnion").tag("TransUnion")
                }
                .pickerStyle(.menu)
                Button("Log") {
                    guard let value = Int(newScore), (300...900).contains(value) else { return }
                    var list = scores
                    list.insert(CreditScoreEntry(score: value, bureau: bureau, date: Date()), at: 0)
                    scoresData = (try? JSONEncoder().encode(list)) ?? scoresData
                    newScore = ""
                }
                .buttonStyle(.bordered)
                .disabled(Int(newScore).map { !(300...900).contains($0) } ?? true)
            }
            // The latest score from each bureau, newest first.
            ForEach(scores.filter { entry in scores.first { $0.bureau == entry.bureau }?.id == entry.id }) { latest in
                let previous = scores.drop { $0.id != latest.id }.dropFirst().first { $0.bureau == latest.bureau }
                HStack {
                    Text("\(latest.score)")
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(latest.score >= 725 ? .green : (latest.score >= 650 ? .orange : H2Theme.overBudget))
                    Text("\(latest.bureau) • \(latest.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if let previous {
                        let delta = latest.score - previous.score
                        Text(delta >= 0 ? "+\(delta)" : "\(delta)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(delta >= 0 ? .green : .red)
                    }
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }
}

struct NearbyFeelPicker: View {
    @EnvironmentObject private var store: AppDataStore
    @AppStorage(NearbyFeel.key) private var feel = NearbyFeel.calm

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker(store.l("Reminders"), selection: $feel) { ForEach(NearbyFeel.allCases) { Text(store.l($0.title)).tag($0) } }
            Text(store.l(feel.detail)).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Home banner

/// Small Home-screen banner shown when you're near a place linked to a vault card.
struct NearbyCardBanner: View {
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var nearby = NearbyCardService.shared
    @ObservedObject private var vault = SecureVaultStore.shared
    @State private var showingVault = false
    @State private var showingCheckout = false

    var body: some View {
        if let suggestion = nearby.suggestions.first, !store.isKidRestrictedMode {
            let matchedItem = vault.visibleItems.first(where: { $0.id == suggestion.itemId })
            let bestCard = CardRewardsOptimizer.bestCardForPlace(suggestion.placeName, in: store.cards)
            let bannerTint = Color(hex: matchedItem?.colorHex ?? "22C55E") ?? .green
            HStack(spacing: 10) {
                Button {
                    H2Haptic.cardPop()
                    showingVault = true
                } label: {
                    HStack(spacing: 12) {
                        Group {
                            if let emoji = matchedItem?.customEmoji, !emoji.isEmpty {
                                Text(emoji).font(.title3)
                            } else {
                                Image(systemName: matchedItem?.kind.icon ?? "wallet.pass.fill")
                                    .font(.title3)
                                    .foregroundStyle(bannerTint)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .background(bannerTint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(store.l("You're near")) \(suggestion.placeName)")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)
                            Text("\(store.l("Tap to show your")) \(suggestion.cardTitle)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let bestCard {
                                Text("\(store.l("Best swipe")): \(bestCard.card.nickname) (\(String(format: "%.1f", bestCard.effectiveRate))%)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(bannerTint)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    H2Haptic.cardPop()
                    showingCheckout = true
                } label: {
                    Text(store.l("Checkout"))
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(bannerTint.opacity(0.22), in: Capsule())
                        .foregroundStyle(bannerTint)
                }
                .buttonStyle(.h2Press)
            }
            .padding(14)
            .background(bannerTint.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(bannerTint.opacity(0.28), lineWidth: 1))
            .sheet(isPresented: $showingVault) {
                CardVaultView(initialItemId: suggestion.itemId)
                    .h2Sheet(store)
            }
            .sheet(isPresented: $showingCheckout) {
                AtTheRegisterCheckoutView(initialPlaceName: suggestion.placeName)
                    .h2Sheet(store)
            }
        }
    }
}
// MARK: - Stocard-Style Instant Brand Picker & Barcode Capture

struct StocardQuickAddSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore

    var onAdded: (VaultItem) -> Void = { _ in }

    @State private var searchText = ""
    @State private var selectedCategory: VaultPassBrandCategory = .all
    @State private var activeDraft: VaultItem?
    @State private var importingStocard = false

    private var filteredBrands: [VaultPassPreset] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return VaultPassPreset.stocardCatalog.filter { preset in
            let catMatch = selectedCategory == .all || preset.brandCategory == selectedCategory
            guard catMatch else { return false }
            guard !query.isEmpty else { return true }
            return preset.title.localizedCaseInsensitiveContains(query)
                || preset.issuer.localizedCaseInsensitiveContains(query)
                || preset.badge.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                            TextField(store.l("Search 35+ brands (Scene+, PC Optimum, Starbucks, Aeroplan...)"), text: $searchText)
                                .h2Autocap(.never)
                                .autocorrectionDisabled()
                            if !searchText.isEmpty {
                                Button { searchText = "" } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(11)
                        .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(VaultPassBrandCategory.allCases) { cat in
                                    let on = selectedCategory == cat
                                    Button {
                                        H2Haptic.tap()
                                        selectedCategory = cat
                                    } label: {
                                        Text(store.l(cat.rawValue))
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(on ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                            .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                H2Haptic.tap()
                                let custom = VaultItem(kind: .membership, title: searchText.trimmingCharacters(in: .whitespacesAndNewlines))
                                activeDraft = custom
                            } label: {
                                Label(store.l("Scan Custom Card"), systemImage: "barcode.viewfinder")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .background(store.activeAccent.primary.opacity(0.22), in: .rect(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)

                            Button {
                                H2Haptic.tap()
                                importingStocard = true
                            } label: {
                                Label(store.l("Import Stocard / .pkpass"), systemImage: "square.and.arrow.down")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .buttonStyle(.plain)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(filteredBrands) { preset in
                                Button {
                                    H2Haptic.tap()
                                    activeDraft = preset.makeVaultItem()
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(preset.emoji)
                                                .font(.title2)
                                                .frame(width: 34, height: 34)
                                                .background(.white.opacity(0.2), in: .rect(cornerRadius: 10, style: .continuous))
                                            Spacer()
                                            Text(preset.badge)
                                                .font(.system(size: 9, weight: .black, design: .rounded))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(.white.opacity(0.22), in: Capsule())
                                        }
                                        Spacer(minLength: 4)
                                        Text(preset.title)
                                            .font(.subheadline.bold())
                                            .lineLimit(1)
                                        Text(preset.issuer)
                                            .font(.caption2)
                                            .opacity(0.84)
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(Color(hex: preset.textHex) ?? .white)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, minHeight: 102, alignment: .leading)
                                    .background(
                                        LinearGradient(
                                            colors: [Color(hex: preset.startHex) ?? .purple, Color(hex: preset.endHex) ?? .black],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: .rect(cornerRadius: 18, style: .continuous)
                                    )
                                }
                                .buttonStyle(.h2Press)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(store.l("Add Loyalty Card"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
            }
            .modifier(PassImporter(isPresented: $importingStocard))
            .sheet(item: $activeDraft) { draft in
                StocardBarcodeCaptureSheet(draft: draft) { saved in
                    activeDraft = nil
                    onAdded(saved)
                    dismiss()
                }
                .environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

private struct StocardBarcodeCaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore

    @State var draft: VaultItem
    var onSaved: (VaultItem) -> Void

    @State private var pinToWatch = true
    @State private var photoPick: PhotosPickerItem?
    @State private var isReadingPhoto = false
    @State private var cameraAvailable = false
    @State private var statusText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        #if canImport(VisionKit) && os(iOS)
                        if cameraAvailable {
                            LiveBarcodeScannerView { scannedValue, detectedFmt in
                                applyDetectedCode(value: scannedValue, format: detectedFmt, source: store.l("Scanned live"))
                            }
                            .frame(height: 230)
                            .clipShape(.rect(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(store.activeAccent.inkHighlight.opacity(0.65), lineWidth: 2)
                            )
                        }
                        #endif

                        if let statusText {
                            Label(statusText, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            TextField(store.l("Card Name (e.g. Scene+, PC Optimum)"), text: $draft.title)
                                .padding(10)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                            TextField(store.l("Card or Membership Number"), text: $draft.barcodeValue)
                                .autocorrectionDisabled()
                                .font(.system(.body, design: .monospaced))
                                .padding(10)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                                .onChange(of: draft.barcodeValue) { _, val in
                                    if draft.number.isEmpty || draft.number != val {
                                        draft.number = val
                                    }
                                    if draft.barcodeFormat == .none && !val.isEmpty {
                                        draft.barcodeFormat = .code128
                                    }
                                }

                            Picker(store.l("Barcode Format"), selection: $draft.barcodeFormat) {
                                ForEach(VaultBarcodeFormat.allCases) { fmt in
                                    Text(fmt.rawValue).tag(fmt)
                                }
                            }
                            .pickerStyle(.menu)

                            let pickTitle = store.l("Read Barcode from Screenshot / Photo")
                            let accentInk = store.activeAccent.inkHighlight
                            PhotosPicker(selection: $photoPick, matching: .images) {
                                HStack(spacing: 8) {
                                    if isReadingPhoto { ProgressView().controlSize(.small) } else { Image(systemName: "photo.on.rectangle.angled") }
                                    Text(pickTitle)
                                        .font(.caption.bold())
                                }
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                                .foregroundStyle(accentInk)
                            }
                            .buttonStyle(.plain)

                            Toggle(store.l("Pin to Apple Watch & Home Widgets"), isOn: $pinToWatch)
                                .font(.caption.bold())
                                .tint(store.activeAccent.primary)
                        }
                        .padding(14)
                        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                        if let cg = VaultBarcodeService.image(for: draft.barcodeValue, format: draft.barcodeFormat) {
                            Image(decorative: cg, scale: 1)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 110)
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(.white, in: .rect(cornerRadius: 14, style: .continuous))
                        }

                        Button {
                            saveNow()
                        } label: {
                            Label(store.l("Save Card & Generate Barcode"), systemImage: "checkmark.circle.fill")
                                .font(.headline.bold())
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                        .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.barcodeValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding()
                }
            }
            .navigationTitle(draft.title.isEmpty ? store.l("Scan Card") : draft.title)
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
            }
            .task {
                #if canImport(VisionKit) && os(iOS)
                if DataScannerViewController.isSupported {
                    let granted = await AVCaptureDevice.requestAccess(for: .video)
                    cameraAvailable = granted && DataScannerViewController.isAvailable
                }
                #endif
            }
            .onChange(of: photoPick) { _, item in
                guard let item else { return }
                Task {
                    isReadingPhoto = true
                    defer { isReadingPhoto = false }
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let detected = await VaultBarcodeService.detectBarcode(in: data) {
                        applyDetectedCode(value: detected.value, format: detected.format, source: store.l("Detected from photo"))
                    } else {
                        statusText = store.l("No barcode found in photo — type number below.")
                    }
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func applyDetectedCode(value: String, format: VaultBarcodeFormat, source: String) {
        draft.barcodeValue = value
        draft.number = value
        if format != .none { draft.barcodeFormat = format }
        statusText = "\(source): \(value)"
        H2Haptic.success()
    }

    private func saveNow() {
        var finalItem = draft
        let cleanTitle = finalItem.title.trimmingCharacters(in: .whitespacesAndNewlines)
        finalItem.title = cleanTitle.isEmpty ? (finalItem.issuer.isEmpty ? "Loyalty Card" : finalItem.issuer) : cleanTitle
        if finalItem.number.isEmpty { finalItem.number = finalItem.barcodeValue }
        if finalItem.linkedPlaces.isEmpty {
            finalItem.linkedPlaces = VaultPlacePresets.suggestions(for: finalItem.title)
        }
        finalItem.isFavorite = pinToWatch
        try? SecureVaultStore.shared.upsert(finalItem)
        if pinToWatch {
            _ = SecureVaultStore.shared.togglePinForOpenPass(id: finalItem.id, forcePin: true)
        }
        SecureVaultStore.shared.syncWatchPasses(enabled: true)
        H2Haptic.success()
        onSaved(finalItem)
    }
}


