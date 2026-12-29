import AVFoundation
import SwiftUI
import PhotosUI
import Vision
#if canImport(UIKit)
import UIKit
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

    private var filtered: [VaultItem] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return vault.visibleItems }
        return vault.visibleItems.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.issuer.localizedCaseInsensitiveContains(query)
                || $0.kind.rawValue.localizedCaseInsensitiveContains(query)
        }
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
            .navigationTitle("Card & ID Vault")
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
                                Task {
                                    if !vault.isUnlocked { await unlock() }
                                    if vault.isUnlocked { importingPasses = true }
                                }
                            } label: {
                                Label(store.l("Import cards"), systemImage: "square.and.arrow.down")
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
                if let initialItemId, let item = vault.visibleItems.first(where: { $0.id == initialItemId }) {
                    viewingItem = item
                } else if !vault.isUnlocked, initialItemId != nil || vault.openItems.isEmpty {
                    await unlock()
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func unlock() async {
        guard !isUnlocking else { return }
        isUnlocking = true
        defer { isUnlocking = false }
        if await vault.unlock(), let initialItemId, let item = vault.items.first(where: { $0.id == initialItemId }) {
            viewingItem = item
        }
    }

    private var lockedContent: some View {
        VStack(spacing: 18) {
            Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                .font(.system(size: 54))
                .foregroundStyle(store.activeAccent.inkHighlight)
            Text("Your vault is locked")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(H2Theme.primaryText)
            Text("Cards, IDs and passport details are encrypted on this iPhone only. They're never synced, backed up, or shared with widgets.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Button {
                Task { await unlock() }
            } label: {
                Label("Unlock with \(NotificationAndSecurityService.biometryDisplayName())", systemImage: "lock.open.fill")
                    .font(.headline)
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.glassProminent)
            .tint(store.activeAccent.primary)
            .disabled(isUnlocking)
            if let error = vault.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }

    /// Everything that needs Face ID, behind one button.
    private var unlockRow: some View {
        Button { Task { await unlock() } } label: {
            HStack(spacing: 12) {
                Image(systemName: NotificationAndSecurityService.biometrySystemImage()).font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l("Show my IDs & payment cards")).font(.system(.headline, design: .rounded))
                    Text(store.l("Your passport, licence & ID also ask for their PIN.")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
            }
            .foregroundStyle(H2Theme.primaryText)
            .padding(16)
            .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        }
        .buttonStyle(.plain)
        .disabled(isUnlocking)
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
                if !nearby.suggestions.isEmpty {
                    nearbySection
                }
                if vault.visibleItems.isEmpty {
                    emptyState
                } else {
                    let health = filtered.filter { $0.kind == .healthCard }
                    if !health.isEmpty {
                        section(title: "FOR EMERGENCIES", items: health)
                    } else if vault.healthCard == nil, searchText.isEmpty {
                        addHealthCard
                    }
                    if !vault.isUnlocked { unlockRow }
                    let favorites = filtered.filter { $0.isFavorite && $0.kind != .healthCard }
                    if !favorites.isEmpty {
                        section(title: "FAVOURITES", items: favorites)
                    }
                    ForEach(VaultItemKind.allCases) { kind in
                        let items = filtered.filter { $0.kind == kind && !$0.isFavorite && kind != .healthCard }
                        if !items.isEmpty {
                            section(title: kind.rawValue.uppercased(), items: items)
                        }
                    }
                }
                if vault.isUnlocked { CreditHealthPanel() }
                nearbySettings
            }
            .padding()
        }
        .searchable(text: $searchText, prompt: "Search cards & IDs")
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add your first card")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(H2Theme.primaryText)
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
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(hex: kind.defaultColorHex)?.opacity(0.35) ?? H2Theme.obsidianElevated)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func section(title: String, items: [VaultItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(H2L10n.t(title))
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)
                .kerning(1.1)
            ForEach(items) { item in
                Button { viewingItem = item } label: {
                    VaultCardFace(item: item, compact: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("NEARBY", systemImage: "location.fill")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(.green)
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
            Text(nearby.isEnabled ? nearby.statusText : "Link places to a card (Scene+ → Cineplex, Rec Room) and BUDget reminds you to use it once you've been there for 2 to 3 minutes. Choose \"Always\" location access so it works with the app closed.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if nearby.isEnabled {
                Button("Refresh nearby places") { Task { await nearby.refresh() } }
                    .font(.caption.weight(.bold))
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
    }
}

// MARK: - Health Card Button

/// One tap to the health card, with no Face ID, so anyone helping can find it. Only shown once a health card is saved.
struct HealthCardButton: View {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    @State private var isShowing = false

    var body: some View {
        Group {
            if let card = vault.healthCard {
                Button { isShowing = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "cross.case.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color(red: 0.86, green: 0.15, blue: 0.2), in: .rect(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.l("Health Card")).font(.system(.headline, design: .rounded))
                            Text(store.l("For emergencies. Tap to open.")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.forward").font(.subheadline.bold()).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(H2Theme.primaryText)
                    .padding(12)
                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $isShowing) {
                    VaultItemDetailView(itemId: card.id).environmentObject(store)
                }
            }
        }
        .onAppear { vault.loadOpenItems() }
    }
}

// MARK: - Card Face

struct VaultCardFace: View {
    let item: VaultItem
    var compact: Bool = false

    var body: some View {
        let base = Color(hex: item.colorHex) ?? .gray
        ZStack(alignment: .topLeading) {
            if let photo = Image(vaultData: item.frontImageData), !compact {
                photo.resizable().scaledToFill()
            } else {
                LinearGradient(colors: [base, base.opacity(0.55), .black.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: item.kind.icon)
                    Text(item.issuer.isEmpty ? item.kind.rawValue : item.issuer)
                        .lineLimit(1)
                    Spacer()
                    if item.isFavorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                    if item.frontImageData != nil { Image(systemName: "photo.fill").opacity(0.8) }
                    if item.barcodeFormat != .none { Image(systemName: item.barcodeFormat == .qr ? "qrcode" : "barcode").opacity(0.8) }
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                Spacer(minLength: compact ? 4 : 18)
                Text(item.title.isEmpty ? item.kind.rawValue : item.title)
                    .font(.system(size: compact ? 18 : 22, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                HStack {
                    if item.kind.needsPIN {
                        Label(H2L10n.t("PIN"), systemImage: "lock.fill").font(.system(size: 13, weight: .semibold, design: .rounded))
                    } else {
                        Text(item.maskedNumber)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    }
                    Spacer()
                    if let status = item.expiryStatus {
                        Text(status.text)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(.black.opacity(0.35))
                            .clipShape(Capsule())
                            .foregroundStyle(status.color == .secondary ? .white.opacity(0.85) : status.color)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .frame(height: compact ? 118 : 200)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.15)))
        .shadow(color: base.opacity(0.35), radius: 10, y: 6)
    }
}

// MARK: - Detail (checkout mode)

struct VaultItemDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var vault = SecureVaultStore.shared
    let itemId: UUID
    /// Left out when the card is only being shown, like the health card in an emergency.
    var onEdit: ((VaultItem) -> Void)?

    @State private var showBack = false
    @State private var revealNumber = false
    @State private var copiedField: String?
    @State private var showingDeleteConfirm = false
    @State private var actionError: String?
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
                            if let cg = VaultBarcodeService.image(for: item.barcodeValue, format: item.barcodeFormat) {
                                VStack(spacing: 8) {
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
            .confirmationDialog("Delete this card?", isPresented: $showingDeleteConfirm, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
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
                // Max brightness helps scanners read barcodes at the till.
                if item?.barcodeFormat != VaultBarcodeFormat.none {
                    previousBrightness = currentScreen?.brightness
                    currentScreen?.brightness = 1.0
                }
            }
            .onDisappear {
                if let previousBrightness { currentScreen?.brightness = previousBrightness }
            }
            #endif
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    #if canImport(UIKit) && os(iOS)
    private var currentScreen: UIScreen? {
        (UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene)?.screen
    }
    #endif

    /// A pass can be looked at without Face ID, but not changed.
    private func change(_ action: @escaping () throws -> Void) {
        Task {
            if !vault.isUnlocked { guard await vault.unlock() else { return } }
            do { try action() } catch { actionError = error.localizedDescription }
        }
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
            VaultCardFace(item: item)
        }
    }

    private func fields(_ item: VaultItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !item.number.isEmpty {
                if item.kind == .healthCard {
                    fieldRow(item.kind.numberLabel, value: item.number, copyValue: item.number)
                } else {
                    fieldRow(item.kind.numberLabel, value: revealNumber ? item.number : item.maskedNumber, copyValue: item.number, trailing: AnyView(
                        Button { revealNumber.toggle() } label: { Image(systemName: revealNumber ? "eye.slash" : "eye") }
                    ))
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
                    .font(.system(size: 10, weight: .bold, design: .rounded))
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
    @State private var isSaving = false
    @State private var saveError: String?
    /// Captured up front so the title doesn't flip to "New Card" if the vault locks mid-edit.
    private let isExistingItem: Bool

    enum CameraTarget: String, Identifiable { case front, back; var id: String { rawValue } }

    init(item: VaultItem) {
        _item = State(initialValue: item)
        _hasIssueDate = State(initialValue: item.issueDate != nil)
        _hasExpiry = State(initialValue: item.expiryDate != nil)
        isExistingItem = SecureVaultStore.shared.visibleItems.contains(where: { $0.id == item.id })
    }

    var body: some View {
        NavigationStack {
            Form {
                if !vault.isUnlocked {
                    lockedBanner
                }

                Section {
                    VaultCardFace(item: item, compact: true)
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
                        Text("For your security BUDget stores only the last 4 digits — never the full number or CVV. Balances, limits and APR live in Wallet → Cards.")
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
                            Text("That number doesn't fit this kind of code. Check it, or pick another format.").font(.caption).foregroundStyle(.orange)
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

                Section("Style & Notes") {
                    ColorPicker("Card colour", selection: Binding(
                        get: { Color(hex: item.colorHex) ?? .gray },
                        set: { item.colorHex = $0.toHex() ?? item.colorHex }
                    ), supportsOpacity: false)
                    Toggle("Favourite", isOn: $item.isFavorite)
                    TextField("Notes", text: $item.notes, axis: .vertical)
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
                CameraCaptureView { data in
                    Task { await ingestPhoto(data, isFront: target == .front) }
                }
                .ignoresSafeArea()
            }
            #endif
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
            if data != nil {
                Button(role: .destructive, action: remove) { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
            }
        }
    }

    private func load(_ pick: PhotosPickerItem?, isFront: Bool) async {
        guard let pick, let data = try? await pick.loadTransferable(type: Data.self) else { return }
        await ingestPhoto(data, isFront: isFront)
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
                .font(.system(size: 11, weight: .black, design: .rounded))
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
                        Text("interest if unpaid").font(.caption2).foregroundStyle(.secondary)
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
                            .font(.caption2).foregroundStyle(.secondary)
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

// MARK: - Home banner

/// Small Home-screen banner shown when you're near a place linked to a vault card.
struct NearbyCardBanner: View {
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var nearby = NearbyCardService.shared
    @State private var showingVault = false

    var body: some View {
        if let suggestion = nearby.suggestions.first, !store.isKidRestrictedMode {
            Button { showingVault = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "wallet.pass.fill")
                        .font(.title3)
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("You're near \(suggestion.placeName)")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(H2Theme.primaryText)
                        Text("Tap to show your \(suggestion.cardTitle) card")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .padding(14)
                .background(Color.green.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showingVault) {
                CardVaultView(initialItemId: suggestion.itemId)
                    .environmentObject(store)
            }
        }
    }
}
