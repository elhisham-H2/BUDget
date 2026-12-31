import SwiftUI
import Combine

// MARK: - App Lock Modes

nonisolated enum AppLockMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case pin = "PIN Code"
    case pattern = "Pattern Lock"
    case passphrase = "Passphrase"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .pin: return "circle.grid.3x3.fill"
        case .pattern: return "scribble.variable"
        case .passphrase: return "keyboard.fill"
        }
    }

    var shortLabel: String {
        switch self {
        case .pin: return "PIN"
        case .pattern: return "Pattern"
        case .passphrase: return "Passphrase"
        }
    }
}

/// A flexible app & document lock (4/6/8/custom PIN, 3x3 pattern, or alphanumeric passphrase).
/// Only salted PBKDF2-SHA512 hashes are persisted in Keychain.
@MainActor
struct PINLock {
    private let account: String
    /// Wrong entries use the same escalating lockout as wrong passwords.
    private let throttleID: UUID

    /// Opens BUDget.
    static let app = PINLock(account: "app-pin", throttleID: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!)
    /// Opens the driver's licence, passport & ID, after the vault itself is open.
    static let documents = PINLock(account: "documents-pin", throttleID: UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!)
    /// Guards Password Vault sensitive actions such as local Apple Passwords CSV import and locked notes.
    static let vault = PINLock(account: "vault-pin", throttleID: UUID(uuidString: "00000000-0000-0000-0000-0000000000A3")!)

    private struct Stored: Codable {
        var salt: String
        var hash: String
        var mode: AppLockMode?
        var pinLength: Int?
    }

    var isSet: Bool { PrivateKeychain.read(account) != nil }

    private var storedRecord: Stored? {
        guard let data = PrivateKeychain.read(account) else { return nil }
        return try? JSONDecoder().decode(Stored.self, from: data)
    }

    var currentMode: AppLockMode {
        storedRecord?.mode ?? .pin
    }

    var configuredPINLength: Int {
        guard let len = storedRecord?.pinLength, (4...12).contains(len) else { return AppPIN.length }
        return len
    }

    @discardableResult
    func set(_ pin: String, defaults: UserDefaults = .standard) -> Bool {
        let len = pin.count
        guard !AppPIN.isTooSimple(pin, requiredLength: len) else { return false }
        return saveSecret(pin, mode: .pin, pinLength: len, defaults: defaults)
    }

    @discardableResult
    func set(_ secret: String, mode: AppLockMode, pinLength: Int? = nil, defaults: UserDefaults = .standard) -> Bool {
        switch mode {
        case .pin:
            let target = pinLength ?? secret.count
            guard (4...12).contains(target), !AppPIN.isTooSimple(secret, requiredLength: target) else { return false }
            return saveSecret(secret, mode: .pin, pinLength: target, defaults: defaults)
        case .pattern:
            guard !AppPIN.isPatternTooSimple(secret) else { return false }
            return saveSecret(secret, mode: .pattern, pinLength: nil, defaults: defaults)
        case .passphrase:
            let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 6 else { return false }
            return saveSecret(trimmed, mode: .passphrase, pinLength: nil, defaults: defaults)
        }
    }

    @discardableResult
    private func saveSecret(_ secret: String, mode: AppLockMode, pinLength: Int?, defaults: UserDefaults) -> Bool {
        let salt = UUID().uuidString
        let record = Stored(salt: salt, hash: PasswordHasher.hash(secret, salt: salt), mode: mode, pinLength: pinLength)
        guard let data = try? JSONEncoder().encode(record),
              PrivateKeychain.write(data, account) else { return false }
        SignInThrottle().save(for: throttleID, defaults: defaults)
        return true
    }

    func remove(defaults: UserDefaults = .standard) {
        PrivateKeychain.delete(account)
        SignInThrottle().save(for: throttleID, defaults: defaults)
    }

    func check(_ entered: String, now: Date = Date(), defaults: UserDefaults = .standard) -> AppPIN.Outcome {
        var throttle = SignInThrottle.load(for: throttleID, defaults: defaults)
        if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }
        let candidate = currentMode == .passphrase ? entered.trimmingCharacters(in: .whitespacesAndNewlines) : entered
        guard let stored = storedRecord,
              PasswordHasher.verify(candidate, salt: stored.salt, stored: stored.hash) else {
            throttle.recordFailure(now: now)
            throttle.save(for: throttleID, defaults: defaults)
            if throttle.isLocked(now: now), let until = throttle.lockedUntil { return .lockedOut(until: until) }
            return .wrong(remaining: throttle.remainingFreeAttempts)
        }
        SignInThrottle().save(for: throttleID, defaults: defaults)
        return .success
    }
}

/// The PIN / Pattern / Passphrase helper for BUDget app lock.
@MainActor
enum AppPIN {
    nonisolated static let length = 6

    enum Outcome: Equatable { case success, wrong(remaining: Int), lockedOut(until: Date) }

    static var isSet: Bool { PINLock.app.isSet }
    static var mode: AppLockMode { PINLock.app.currentMode }
    static var pinLength: Int { PINLock.app.configuredPINLength }
    static func remove() { PINLock.app.remove() }

    /// Validates numeric PINs (default 6 digits when called with 1 arg, or explicit 4...12 length).
    /// Rejects repeated digits (000000) and simple sequential runs (123456, 654321).
    static func isTooSimple(_ pin: String, requiredLength: Int = AppPIN.length) -> Bool {
        guard (4...12).contains(requiredLength) else { return true }
        let digits = pin.compactMap(\.wholeNumberValue)
        guard digits.count == pin.count, digits.count == requiredLength else { return true }
        let steps = Set(zip(digits.dropFirst(), digits).map { $0 - $1 })
        return steps == [0] || steps == [1] || steps == [-1]
    }

    static func isPatternTooSimple(_ pattern: String) -> Bool {
        let nodes = pattern.split(separator: "-").compactMap { Int($0) }
        guard nodes.count >= 4, nodes.count <= 9, Set(nodes).count == nodes.count else { return true }
        // Disallow purely straight lines of 3-4 adjacent nodes on a single row? Allow 4+ L/Z/diagonal shapes
        return false
    }
}

// MARK: - Interactive PIN Pad

/// Dots & a number pad supporting 4, 6, 8 or custom (4...12) digit PINs.
struct PINPad: View {
    @EnvironmentObject var store: AppDataStore
    @Binding var pin: String
    var targetLength: Int = AppPIN.length
    var onComplete: (String) -> Void

    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: targetLength > 6 ? 10 : 14) {
                ForEach(0..<targetLength, id: \.self) { index in
                    Circle()
                        .fill(index < pin.count ? store.activeAccent.inkHighlight : Color.clear)
                        .stroke(store.activeAccent.inkHighlight, lineWidth: 1.5)
                        .frame(width: targetLength > 8 ? 10 : 13, height: targetLength > 8 ? 10 : 13)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(store.l("PIN"))
            .accessibilityValue("\(pin.count) / \(targetLength)")

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(74), spacing: 18), count: 3), spacing: 12) {
                ForEach(keys, id: \.self) { key in
                    if key.isEmpty {
                        Color.clear.frame(width: 70, height: 70)
                    } else {
                        Button { press(key) } label: {
                            Text(key)
                                .font(.system(size: 27, weight: .semibold, design: .rounded))
                                .foregroundStyle(H2Theme.primaryText)
                                .frame(width: 70, height: 70)
                                .background(H2Theme.obsidianElevated, in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(key == "⌫" ? store.l("Delete") : key)
                    }
                }
            }
        }
        // Number pads run left to right in Arabic too.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func press(_ key: String) {
        if key == "⌫" {
            if !pin.isEmpty { pin.removeLast() }
        } else if pin.count < targetLength {
            pin += key
            if pin.count == targetLength { onComplete(pin) }
        }
    }
}

// MARK: - Interactive 3x3 Pattern Grid

struct PatternLockGrid: View {
    @EnvironmentObject var store: AppDataStore
    var onComplete: (String) -> Void

    @State private var selectedNodes: [Int] = []
    @State private var currentDragLocation: CGPoint?
    @State private var gridSize: CGSize = .init(width: 240, height: 240)

    private func center(for node: Int, in size: CGSize) -> CGPoint {
        let index = node - 1
        let col = CGFloat(index % 3)
        let row = CGFloat(index / 3)
        let cellW = size.width / 3
        let cellH = size.height / 3
        return CGPoint(x: cellW * (col + 0.5), y: cellH * (row + 0.5))
    }

    private func nodeAt(point: CGPoint, in size: CGSize) -> Int? {
        for node in 1...9 {
            let c = center(for: node, in: size)
            if hypot(point.x - c.x, point.y - c.y) <= min(size.width, size.height) * 0.145 {
                return node
            }
        }
        return nil
    }

    var body: some View {
        ZStack {
            Canvas { context, size in
                guard !selectedNodes.isEmpty else { return }
                var path = Path()
                for (offset, node) in selectedNodes.enumerated() {
                    let pt = center(for: node, in: size)
                    if offset == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                if let drag = currentDragLocation {
                    path.addLine(to: drag)
                }
                context.stroke(
                    path,
                    with: .color(store.activeAccent.inkHighlight.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                )
            }
            .allowsHitTesting(false)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 0) {
                ForEach(1...9, id: \.self) { node in
                    let isSelected = selectedNodes.contains(node)
                    ZStack {
                        Circle()
                            .fill(isSelected ? store.activeAccent.primary.opacity(0.28) : H2Theme.obsidianElevated)
                            .frame(width: 52, height: 52)
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? store.activeAccent.inkHighlight : Color.white.opacity(0.14), lineWidth: isSelected ? 2.5 : 1)
                            )
                        Circle()
                            .fill(isSelected ? store.activeAccent.inkHighlight : Color.white.opacity(0.45))
                            .frame(width: isSelected ? 16 : 11, height: isSelected ? 16 : 11)
                    }
                    .frame(height: 80)
                }
            }
        }
        .frame(width: 240, height: 240)
        .contentShape(Rectangle())
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { gridSize = geo.size }
                    .onChange(of: geo.size) { _, newSize in gridSize = newSize }
            }
        )
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    currentDragLocation = value.location
                    if let hit = nodeAt(point: value.location, in: gridSize), !selectedNodes.contains(hit) {
                        selectedNodes.append(hit)
                        #if os(iOS)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        #endif
                    }
                }
                .onEnded { _ in
                    currentDragLocation = nil
                    let pattern = selectedNodes.map(String.init).joined(separator: "-")
                    selectedNodes = []
                    if !pattern.isEmpty {
                        onComplete(pattern)
                    }
                }
        )
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Unlock View + Multi-Path Recovery

struct PINUnlockView: View {
    @EnvironmentObject var store: AppDataStore
    var lock = PINLock.app
    var forgotTitle = "Forgot lock? Recover access"
    var onUnlock: () -> Void
    var onForgot: () -> Void

    @State private var pin = ""
    @State private var passphrase = ""
    @State private var message: String?
    @State private var showingRecoverySheet = false

    private var mode: AppLockMode { lock.currentMode }

    var body: some View {
        VStack(spacing: 16) {
            Text(store.l(promptTitle))
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(H2Theme.primaryText)

            switch mode {
            case .pin:
                PINPad(pin: $pin, targetLength: lock.configuredPINLength, onComplete: check)
            case .pattern:
                PatternLockGrid(onComplete: check)
                Text(store.l("Draw your pattern to unlock"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .passphrase:
                VStack(spacing: 12) {
                    SecureField(store.l("Enter passphrase"), text: $passphrase)
                        .textContentType(.password)
                        .autocorrectionDisabled(true)
                        .padding(14)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 14, style: .continuous))
                        .frame(maxWidth: 300)
                        .onSubmit { check(passphrase) }

                    Button {
                        check(passphrase)
                    } label: {
                        Text(store.l("Unlock"))
                            .font(.headline.bold())
                            .frame(maxWidth: 260)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(store.activeAccent.primary)
                    .disabled(passphrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if let message {
                Text(message)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            HStack(spacing: 16) {
                if NotificationAndSecurityService.hasDevicePasscode {
                    Button {
                        onForgot()
                    } label: {
                        Label(NotificationAndSecurityService.biometryDisplayName(), systemImage: NotificationAndSecurityService.biometrySystemImage())
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }

                Button(store.l(forgotTitle)) {
                    showingRecoverySheet = true
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $showingRecoverySheet) {
            ForgotAppLockSheet(lock: lock) {
                showingRecoverySheet = false
                message = nil
                onUnlock()
            }
            .environmentObject(store)
        }
    }

    private var promptTitle: String {
        switch mode {
        case .pin: return "Enter your PIN"
        case .pattern: return "Draw your pattern"
        case .passphrase: return "Enter your passphrase"
        }
    }

    private func check(_ entered: String) {
        switch lock.check(entered) {
        case .success:
            message = nil
            onUnlock()
        case .wrong(let remaining):
            message = "\(store.l("Incorrect \(mode.shortLabel.lowercased()). Tries left:")) \(remaining)"
        case .lockedOut(let until):
            message = SignInOutcome.lockedOut(until: until).message
        }
        pin = ""
        passphrase = ""
    }
}

// MARK: - Multi-Path App Lock Recovery Sheet

struct ForgotAppLockSheet: View {
    enum RecoveryMethod: String, CaseIterable, Identifiable {
        case biometrics = "Face ID"
        case password = "Password"
        case emailCode = "Email Code"
        case twoFactor = "2FA / Recovery"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    let lock: PINLock
    var onRecovered: () -> Void

    @State private var method: RecoveryMethod = .password
    @State private var accountPassword = ""
    @State private var emailCodeInput = ""
    @State private var twoFactorInput = ""
    @State private var issuedCodePreview: String?
    @State private var removeLockAfterRecovery = true
    @State private var error: String?
    @State private var isWorking = false

    private var profile: UserAccountProfile? { store.activeProfile }

    private var availableMethods: [RecoveryMethod] {
        var list: [RecoveryMethod] = []
        if NotificationAndSecurityService.hasDevicePasscode { list.append(.biometrics) }
        if profile?.passwordHash.isEmpty == false { list.append(.password) }
        if let email = profile?.email, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { list.append(.emailCode) }
        if profile?.isTwoFactorEnabled == true || !(profile?.recoveryCodeHashes.isEmpty ?? true) {
            list.append(.twoFactor)
        }
        return list.isEmpty ? [.emailCode] : list
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.l("Recovery method"), selection: $method) {
                        ForEach(availableMethods) { option in
                            Text(option == .biometrics ? NotificationAndSecurityService.biometryDisplayName() : store.l(option.rawValue))
                                .tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(store.l("Recover BUDget Access"))
                } footer: {
                    Text(store.l("Verify your identity using one of your trusted credentials to unlock or clear your forgotten app lock."))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    switch method {
                    case .biometrics:
                        Button {
                            verifyWithBiometrics()
                        } label: {
                            HStack {
                                if isWorking { ProgressView() }
                                Label("Verify with \(NotificationAndSecurityService.biometryDisplayName())", systemImage: NotificationAndSecurityService.biometrySystemImage())
                                    .fontWeight(.bold)
                            }
                        }
                        .disabled(isWorking)

                    case .password:
                        SecureField(store.l("Account password"), text: $accountPassword)
                            .textContentType(.password)
                        Button(store.l("Verify & Unlock")) {
                            verifyWithPassword()
                        }
                        .fontWeight(.bold)
                        .disabled(accountPassword.isEmpty)

                    case .emailCode:
                        let email = profile?.email ?? ""
                        if email.isEmpty {
                            Text(store.l("No email is saved on this profile yet. Use another recovery method or add one in Settings."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            LabeledContent(store.l("Email"), value: email)
                            Button(issuedCodePreview == nil ? store.l("Send 6-Digit Verification Code") : store.l("Resend Code")) {
                                sendEmailCode(to: email)
                            }
                            if let issuedCodePreview {
                                HStack {
                                    Image(systemName: "envelope.badge.shield.half.filled")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                    Text(store.l("Offline delivery code: \(issuedCodePreview) (expires in 10 min)"))
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            TextField(store.l("Enter 6-digit code"), text: $emailCodeInput)
                                .h2DecimalKeyboard()
                                .textContentType(.oneTimeCode)
                            Button(store.l("Verify Code & Unlock")) {
                                verifyEmailCode()
                            }
                            .fontWeight(.bold)
                            .disabled(emailCodeInput.filter(\.isNumber).count != 6)
                        }

                    case .twoFactor:
                        TextField(store.l("Authenticator 6-digit code or recovery code"), text: $twoFactorInput)
                            .autocorrectionDisabled(true)
                            .textContentType(.oneTimeCode)
                        Button(store.l("Verify & Unlock")) {
                            verifyTwoFactor()
                        }
                        .fontWeight(.bold)
                        .disabled(twoFactorInput.trimmingCharacters(in: .whitespaces).count < 6)
                    }

                    Toggle(store.l("Remove forgotten lock after verifying"), isOn: $removeLockAfterRecovery)
                        .tint(store.activeAccent.primary)

                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Forgot App Lock"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
            }
            .onAppear {
                if !availableMethods.contains(method), let first = availableMethods.first {
                    method = first
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func verifyWithBiometrics() {
        isWorking = true
        error = nil
        Task {
            let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: "Recover access to BUDget")
            isWorking = false
            if outcome.succeeded {
                completeRecovery(via: NotificationAndSecurityService.biometryDisplayName())
            } else {
                error = outcome.failureMessage ?? "Verification failed."
            }
        }
    }

    private func verifyWithPassword() {
        error = nil
        switch store.confirmActivePassword(accountPassword) {
        case .success:
            completeRecovery(via: "account password")
        case .failure(let err):
            error = err.localizedDescription
        }
    }

    private func sendEmailCode(to email: String) {
        guard let accountId = profile?.id else { return }
        error = nil
        let code = EmailVerificationService.shared.issueCode(for: accountId, email: email)
        issuedCodePreview = code
        if let cloud = CloudAccount(profileID: accountId) {
            Task { try? await cloud.sendPasswordReset(email: email, language: store.appLanguage) }
        }
    }

    private func verifyEmailCode() {
        error = nil
        guard let accountId = profile?.id else { return }
        if EmailVerificationService.shared.verify(emailCodeInput, for: accountId) {
            completeRecovery(via: "email code")
        } else {
            error = store.l("Invalid or expired verification code.")
        }
    }

    private func verifyTwoFactor() {
        error = nil
        guard let profile else { return }
        if let secret = profile.twoFactorSecret, TOTP.verify(twoFactorInput, secret: secret) {
            completeRecovery(via: "authenticator")
            return
        }
        if store.verifyRecoveryCodeForActiveProfile(twoFactorInput) {
            completeRecovery(via: "recovery code")
            return
        }
        error = store.l("That 2FA or recovery code did not match.")
    }

    private func completeRecovery(via channel: String) {
        if removeLockAfterRecovery {
            lock.remove()
        }
        if let profileId = store.activeProfileId {
            store.logSecurityEvent(.appLockRecovered, accountId: profileId, detail: "via \(channel)")
        }
        onRecovered()
        dismiss()
    }
}

// MARK: - Multi-Modal Lock Setup Sheet

struct PINSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var lock = PINLock.app
    var title = "App Lock Setup"
    var onSaved: () -> Void

    @State private var selectedMode: AppLockMode = .pin
    @State private var selectedLength: Int = 6
    @State private var useCustomLength = false
    @State private var customLength = 5

    @State private var pin = ""
    @State private var passphraseInput = ""
    @State private var firstSecret: String?
    @State private var message: String?

    private var activePINLength: Int { useCustomLength ? customLength : selectedLength }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker(store.l("Lock Type"), selection: $selectedMode) {
                        ForEach(AppLockMode.allCases) { mode in
                            Text(store.l(mode.shortLabel)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .onChange(of: selectedMode) { _, _ in
                        resetEntry()
                    }

                    if selectedMode == .pin {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                ForEach([4, 6, 8], id: \.self) { len in
                                    Button("\(len) digits") {
                                        useCustomLength = false
                                        selectedLength = len
                                        resetEntry()
                                    }
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(!useCustomLength && selectedLength == len ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                    .foregroundStyle(H2Theme.primaryText)
                                }
                                Button("Custom") {
                                    useCustomLength = true
                                    resetEntry()
                                }
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(useCustomLength ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                .foregroundStyle(H2Theme.primaryText)
                            }
                            if useCustomLength {
                                Stepper("Length: \(customLength) digits", value: $customLength, in: 4...12)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 36)
                                    .onChange(of: customLength) { _, _ in resetEntry() }
                            }
                        }
                    }

                    Text(store.l(headerInstruction))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(H2Theme.primaryText)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)

                    switch selectedMode {
                    case .pin:
                        PINPad(pin: $pin, targetLength: activePINLength, onComplete: handlePin)
                    case .pattern:
                        PatternLockGrid(onComplete: handlePattern)
                    case .passphrase:
                        VStack(spacing: 12) {
                            SecureField(store.l(firstSecret == nil ? "Enter passphrase (min 6 chars)" : "Confirm passphrase"), text: $passphraseInput)
                                .textContentType(.newPassword)
                                .autocorrectionDisabled(true)
                                .padding(14)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 14, style: .continuous))
                                .frame(maxWidth: 300)
                                .onSubmit { handlePassphrase(passphraseInput) }

                            Button(store.l(firstSecret == nil ? "Next" : "Save Passphrase")) {
                                handlePassphrase(passphraseInput)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(store.activeAccent.primary)
                            .disabled(passphraseInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 6)
                        }
                    }

                    Text(message ?? store.l(footerHint))
                        .font(.caption)
                        .foregroundStyle(message == nil ? Color.secondary : Color.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l(title))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var headerInstruction: String {
        switch selectedMode {
        case .pin:
            return firstSecret == nil ? "Choose a \(activePINLength)-digit PIN" : "Enter it again"
        case .pattern:
            return firstSecret == nil ? "Draw a 3×3 pattern (4+ dots)" : "Draw it again to confirm"
        case .passphrase:
            return firstSecret == nil ? "Choose a lock passphrase" : "Re-enter your passphrase"
        }
    }

    private var footerHint: String {
        switch selectedMode {
        case .pin: return "Avoid birthdays and simple sequences like 123456 or 0000."
        case .pattern: return "Connect at least 4 dots. Stored locally with PBKDF2-SHA512."
        case .passphrase: return "Use 6+ characters with letters, numbers, or symbols."
        }
    }

    private func resetEntry() {
        pin = ""
        passphraseInput = ""
        firstSecret = nil
        message = nil
    }

    private func handlePin(_ entered: String) {
        pin = ""
        guard let chosen = firstSecret else {
            if AppPIN.isTooSimple(entered, requiredLength: activePINLength) {
                message = store.l("That PIN is too easy to guess.")
            } else {
                firstSecret = entered
                message = nil
            }
            return
        }
        guard chosen == entered else {
            firstSecret = nil
            message = store.l("The PINs didn't match. Try again.")
            return
        }
        saveLock(entered, mode: .pin, pinLength: activePINLength)
    }

    private func handlePattern(_ entered: String) {
        guard let chosen = firstSecret else {
            if AppPIN.isPatternTooSimple(entered) {
                message = store.l("Connect at least 4 dots.")
            } else {
                firstSecret = entered
                message = nil
            }
            return
        }
        guard chosen == entered else {
            firstSecret = nil
            message = store.l("Patterns did not match. Draw the first pattern again.")
            return
        }
        saveLock(entered, mode: .pattern, pinLength: nil)
    }

    private func handlePassphrase(_ entered: String) {
        let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        passphraseInput = ""
        guard let chosen = firstSecret else {
            guard trimmed.count >= 6 else {
                message = store.l("Use at least 6 characters.")
                return
            }
            firstSecret = trimmed
            message = nil
            return
        }
        guard chosen == trimmed else {
            firstSecret = nil
            message = store.l("Passphrases did not match. Try again.")
            return
        }
        saveLock(trimmed, mode: .passphrase, pinLength: nil)
    }

    private func saveLock(_ secret: String, mode: AppLockMode, pinLength: Int?) {
        if lock.set(secret, mode: mode, pinLength: pinLength) {
            if let profileId = store.activeProfileId {
                store.logSecurityEvent(.appLockEnabled, accountId: profileId, detail: mode.shortLabel)
            }
            onSaved()
            dismiss()
        } else {
            firstSecret = nil
            message = store.l("Could not save lock. Try again.")
        }
    }
}
// MARK: - Vault PIN Two-Factor Gate Sheet

struct VaultPINGateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var title: String = "Vault Security Check"
    var subtitle: String = "Enter your Vault PIN to continue."
    var onAuthorized: () -> Void

    @State private var showingSetup = false

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(store.activeAccent.primary.opacity(0.18))
                                .frame(width: 72, height: 72)
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .padding(.top, 8)

                        VStack(spacing: 6) {
                            Text(store.l(title))
                                .font(.system(.title3, design: .rounded, weight: .heavy))
                                .foregroundStyle(H2Theme.primaryText)
                            Text(store.l(subtitle))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }

                        if PINLock.vault.isSet {
                            PINUnlockView(
                                lock: .vault,
                                forgotTitle: "Forgot Vault PIN? Reset with Face ID",
                                onUnlock: {
                                    onAuthorized()
                                    dismiss()
                                },
                                onForgot: {
                                    Task {
                                        let reason = store.l("Reset your Vault PIN")
                                        if await NotificationAndSecurityService.confirmFace(reason: reason) {
                                            showingSetup = true
                                        }
                                    }
                                }
                            )
                            .environmentObject(store)
                        } else {
                            VStack(spacing: 12) {
                                Text(store.l("Create a dedicated Vault PIN (stored only in your iPhone Keychain) to pair with Face ID for CSV imports and locked notes."))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 20)

                                Button {
                                    showingSetup = true
                                } label: {
                                    Label(store.l("Create Vault PIN"), systemImage: "key.fill")
                                        .font(.headline.bold())
                                        .frame(maxWidth: .infinity, minHeight: 50)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(store.activeAccent.primary)
                                .padding(.horizontal, 24)
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
            .navigationTitle(store.l("Vault PIN"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
            }
            .sheet(isPresented: $showingSetup) {
                PINSetupSheet(lock: .vault, title: "Vault PIN Setup") {
                    onAuthorized()
                    dismiss()
                }
                .environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

