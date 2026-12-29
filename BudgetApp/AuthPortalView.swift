import Combine
import SwiftUI
import UniformTypeIdentifiers
import os

private let h2PortalAuthLogger = Logger(subsystem: "ca.sheridancollege.BudgetApp", category: "AuthPortal")

struct AuthPortalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var isModalSwitcher: Bool = false

    @State private var selectedProfileForLogin: UserAccountProfile?
    @State private var selectedProfilePassword: String = ""
    @State private var selectedProfileError: String?
    @State private var showingCreateAccount = false
    @State private var showingExistingAccountLogin = false
    @State private var isAuthenticatingBiometrics = false
    @State private var biometricErrorMessage: String? = nil
    @State private var profilePendingDeletion: UserAccountProfile? = nil
    @State private var cloudDeletion: CloudDeletionTarget?
    @State private var showingTwoFactorPrompt = false
    @State private var forgotPasswordUsername: ForgotPasswordTarget?
    @StateObject private var gate = IdentityGate()

    var body: some View {
        ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    Spacer(minLength: 18)

                    // Quick Language & Appearance Bar
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.appLanguage = store.appLanguage == .english ? .arabic : .english
                            }
                        } label: {
                            Label(store.appLanguage == .english ? "العربية" : "English", systemImage: "globe")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(H2Theme.obsidianSurface)
                                .overlay(Capsule().stroke(H2Theme.subtleStroke, lineWidth: 1))
                                .clipShape(Capsule())
                                .foregroundStyle(H2Theme.primaryText)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Menu {
                            ForEach(AppAppearanceMode.allCases) { mode in
                                Button {
                                    store.appearanceMode = mode
                                } label: {
                                    Label(store.l(mode.rawValue), systemImage: mode.iconName)
                                }
                            }
                        } label: {
                            Label(store.l(store.appearanceMode.rawValue), systemImage: store.appearanceMode.iconName)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(H2Theme.obsidianSurface)
                                .overlay(Capsule().stroke(H2Theme.subtleStroke, lineWidth: 1))
                                .clipShape(Capsule())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                    }

                    // Brand Hero with Black & Royal Purple Glass H² Logo
                    VStack(spacing: 14) {
                        Image(AppIconChoice.current.logo)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .stroke(H2Theme.borderGradient(), lineWidth: 1.5)
                            )
                            .shadow(color: H2Theme.royalPurple.opacity(0.55), radius: 26, x: 0, y: 10)

                        Text("BUDget")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [H2Theme.primaryText, store.activeAccent.inkHighlight],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )

                        Text("POWERED BY H² • YOUR FINANCIAL BUDDY")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(store.activeAccent.inkHighlight)
                            .kerning(1.8)
                    }

                    // Existing Accounts Vaults or Clean Welcome State
                    if store.profiles.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "wallet.bifold.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(store.activeAccent.inkHighlight)

                            Text(store.l("Welcome to BUDget"))
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)

                            Text(store.l("Create a private account to track budgets, bills, cards, and goals. All financial data stays stored locally on your device."))
                                .font(.system(size: 13, design: .rounded))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .h2ObsidianCard(cornerRadius: 20, glow: 0.22)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(store.l("SAVED PROFILES"))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            ForEach(store.profiles) { profile in
                                Button {
                                    handleProfileTap(profile)
                                } label: {
                                    HStack(spacing: 14) {
                                        Text(profile.avatarEmoji)
                                            .font(.system(size: 28))
                                            .frame(width: 52, height: 52)
                                            .background(
                                                Circle()
                                                    .fill(profile.themeAccent.primary.opacity(0.22))
                                                    .overlay(Circle().stroke(profile.themeAccent.inkHighlight.opacity(0.5), lineWidth: 1))
                                            )

                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack(spacing: 6) {
                                                Text(profile.displayName)
                                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                                    .foregroundStyle(H2Theme.primaryText)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.75)

                                                Text(store.l(profile.role.rawValue).uppercased())
                                                    .font(.system(size: 9, weight: .black, design: .rounded))
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 3)
                                                    .background(profile.themeAccent.primary.opacity(0.24))
                                                    .foregroundStyle(profile.themeAccent.inkHighlight)
                                                    .clipShape(Capsule())
                                            }

                                            HStack(spacing: 6) {
                                                let workspaceColor = Color(hex: profile.workspaceMode.badgeColorHex) ?? profile.themeAccent.primary
                                                HStack(spacing: 4) {
                                                    Image(systemName: profile.workspaceMode.iconName)
                                                        .font(.system(size: 9, weight: .bold))
                                                    Text(store.l(profile.workspaceMode.rawValue).uppercased())
                                                        .font(.system(size: 9, weight: .black, design: .rounded))
                                                        .lineLimit(1)
                                                }
                                                .fixedSize(horizontal: true, vertical: false)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 3)
                                                .background(workspaceColor.opacity(0.22))
                                                .foregroundStyle(workspaceColor)
                                                .clipShape(Capsule())

                                                Text("@\(profile.username) • \(profile.currency.rawValue) Vault")
                                                    .font(.system(size: 12, design: .rounded))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.75)
                                            }
                                        }

                                        Spacer()

                                        Image(systemName: profile.passwordHash.isEmpty ? "arrow.right.circle.fill" : "lock.fill")
                                            .font(.title3)
                                            .foregroundStyle(profile.themeAccent.inkHighlight)
                                    }
                                    .padding(14)
                                    .h2ObsidianCard(cornerRadius: 20, accent: profile.themeAccent, glow: 0.22)
                                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        gate.run(store.l("Delete this account"), store: store, profile: profile) { profilePendingDeletion = profile }
                                    } label: {
                                        Label("Remove Profile", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    // Password Prompt when selecting a protected account
                    if !store.profiles.isEmpty, let target = selectedProfileForLogin {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Unlock \(target.displayName)")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(H2Theme.primaryText)
                                Spacer()
                                Button(store.l("Cancel")) {
                                    selectedProfileForLogin = nil
                                    selectedProfilePassword = ""
                                    selectedProfileError = nil
                                }
                                .font(.caption)
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            }

                            SecureField("Enter Password or PIN", text: $selectedProfilePassword)
                                .submitLabel(.go)
                                .onSubmit {
                                    signInSelectedProfile(target)
                                }
                                .padding(12)
                                .background(H2Theme.obsidianElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(H2Theme.primaryText)

                            if let selectedProfileError {
                                Text(selectedProfileError)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }

                            Button("Forgot password?") {
                                forgotPasswordUsername = ForgotPasswordTarget(username: target.username)
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.activeAccent.inkHighlight)

                            Button {
                                signInSelectedProfile(target)
                            } label: {
                                Text(store.l("Sign In to Vault"))
                                    .font(.headline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(H2Theme.royalPurple)

                            if NotificationAndSecurityService.canUseBiometrics() {
                                Button {
                                    authenticateWithBiometrics(for: target)
                                } label: {
                                    HStack(spacing: 8) {
                                        if isAuthenticatingBiometrics {
                                            ProgressView()
                                                .tint(store.activeAccent.inkHighlight)
                                        } else {
                                            Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                                        }
                                        Text(store.l("Use \(NotificationAndSecurityService.biometryDisplayName())"))
                                    }
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                }
                                .buttonStyle(.bordered)
                                .tint(store.activeAccent.inkHighlight)
                                .disabled(isAuthenticatingBiometrics)
                            }
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 20, glow: 0.25)
                    }

                    if let biometricErrorMessage {
                        Text(biometricErrorMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }

                    // Actions: Use Face ID, Sign In to Existing Account & Create Account
                    VStack(spacing: 12) {
                        if !store.profiles.isEmpty,
                           NotificationAndSecurityService.canUseBiometrics(),
                           let preferredProfile = selectedProfileForLogin ?? store.activeProfile ?? store.profiles.first {
                            Button {
                                authenticateWithBiometrics(for: preferredProfile)
                            } label: {
                                HStack(spacing: 8) {
                                    if isAuthenticatingBiometrics {
                                        ProgressView()
                                            .tint(store.activeAccent.inkHighlight)
                                    } else {
                                        Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                                    }
                                    Text("\(store.l("Use \(NotificationAndSecurityService.biometryDisplayName())")) • @\(preferredProfile.username) (\(store.l(preferredProfile.workspaceMode.rawValue)))")
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .foregroundStyle(H2Theme.primaryText)
                                .background(H2Theme.obsidianSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(store.activeAccent.inkHighlight.opacity(0.6), lineWidth: 1.2)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(isAuthenticatingBiometrics)
                        }

                        Button {
                            showingExistingAccountLogin = true
                        } label: {
                            Label(store.l("Sign In to Existing Account"), systemImage: "person.crop.circle.badge.checkmark")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .foregroundStyle(H2Theme.primaryText)
                                .background(H2Theme.obsidianSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(store.activeAccent.inkHighlight.opacity(0.65), lineWidth: 1.2)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            showingCreateAccount = true
                        } label: {
                            Label(
                                store.profiles.isEmpty ? store.l("Create Account") : store.l("Create Fresh Account"),
                                systemImage: "person.badge.plus"
                            )
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(.white)
                            .background(H2Theme.accentGradient())
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: H2Theme.royalPurple.opacity(0.45), radius: 14, x: 0, y: 6)
                        }
                        .buttonStyle(.plain)
                    }

                    // Local Storage & Widgets Status Pill
                    HStack(spacing: 8) {
                        Image(systemName: "internaldrive.fill")
                            .foregroundStyle(H2Theme.orchidGlow)
                        Text(store.l("On-Device SQLite Storage • Widgets & Live Activities"))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)

                    Spacer(minLength: 30)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .h2InteractiveKeyboardDismiss()
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
        .onChange(of: store.activeProfileId) { oldId, newId in
            if isModalSwitcher, newId != oldId, store.isSignedIn {
                showingExistingAccountLogin = false
                showingCreateAccount = false
                dismiss()
            }
        }
        .sheet(isPresented: $showingTwoFactorPrompt) {
            TwoFactorPromptSheet {
                selectedProfileForLogin = nil
                selectedProfilePassword = ""
                selectedProfileError = nil
                if isModalSwitcher { dismiss() }
            }
            .environmentObject(store)
        }
        .identityGate(gate)
        .sheet(item: $forgotPasswordUsername) { target in
            ForgotPasswordSheet(initialUsername: target.username)
                .environmentObject(store)
        }
        .sheet(isPresented: $showingExistingAccountLogin) {
            SignInExistingAccountSheet()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .sheet(isPresented: $showingCreateAccount) {
            CreateFreshAccountSheet()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
        }
        .alert(
            "Remove Profile?",
            isPresented: Binding(
                get: { profilePendingDeletion != nil },
                set: { if !$0 { profilePendingDeletion = nil } }
            )
        ) {
            Button(store.l("Cancel"), role: .cancel) {
                profilePendingDeletion = nil
            }
            Button(store.l(pendingHasCloudAccount ? "Delete profile only" : "Remove"), role: .destructive) {
                if let target = profilePendingDeletion {
                    removeProfile(target.id)
                    profilePendingDeletion = nil
                }
            }
            if pendingHasCloudAccount, let target = profilePendingDeletion {
                Button(store.l("Delete cloud account too"), role: .destructive) {
                    cloudDeletion = CloudDeletionTarget(id: target.id)
                    profilePendingDeletion = nil
                }
            }
        } message: {
            if let target = profilePendingDeletion {
                Text("Remove @\(target.username) (\(target.displayName)) from this device?\(pendingHasCloudAccount ? "\n\n" + store.l("Your BUDget Cloud account isn't deleted with this profile. It keeps its copy of your budget unless you delete it too.") : "")")
            }
        }
        .cloudAccountDeletion(for: $cloudDeletion, thenDeleteProfile: removeProfile)
    }

    private var pendingHasCloudAccount: Bool {
        profilePendingDeletion.map { store.hasCloudAccount($0.id) } ?? false
    }

    private func removeProfile(_ id: UUID) {
        if selectedProfileForLogin?.id == id {
            selectedProfileForLogin = nil
            selectedProfilePassword = ""
            selectedProfileError = nil
        }
        store.deleteAccount(id: id)
    }

    private func signInSelectedProfile(_ target: UserAccountProfile) {
        let outcome = store.attemptSignIn(usernameOrEmail: target.username, password: selectedProfilePassword)
        switch outcome {
        case .success:
            selectedProfileForLogin = nil
            selectedProfilePassword = ""
            selectedProfileError = nil
            biometricErrorMessage = nil
            if isModalSwitcher { dismiss() }
        case .needsTwoFactor:
            selectedProfileError = nil
            showingTwoFactorPrompt = true
        default:
            selectedProfilePassword = ""
            selectedProfileError = outcome.message
        }
    }

    private func handleProfileTap(_ profile: UserAccountProfile) {
        h2PortalAuthLogger.notice("handleProfileTap profile=\(profile.username, privacy: .private) hasPassword=\(!profile.passwordHash.isEmpty) biometricLock=\(store.isBiometricLockEnabled)")
        biometricErrorMessage = nil
        if profile.passwordHash.isEmpty {
            if store.isBiometricLockEnabled {
                authenticateWithBiometrics(for: profile)
            } else {
                store.quickSignIn(profile: profile)
                if isModalSwitcher { dismiss() }
            }
        } else {
            withAnimation {
                selectedProfileForLogin = profile
                selectedProfilePassword = ""
                selectedProfileError = nil
            }
        }
    }

    private func authenticateWithBiometrics(for profile: UserAccountProfile) {
        h2PortalAuthLogger.notice("authenticateWithBiometrics called isAuthenticating=\(isAuthenticatingBiometrics) profile=\(profile.username, privacy: .private)")
        guard !isAuthenticatingBiometrics else { return }
        isAuthenticatingBiometrics = true
        biometricErrorMessage = nil
        selectedProfileError = nil

        Task {
            let outcome = await NotificationAndSecurityService.authenticateDetailed(
                reason: "Sign in as \(profile.displayName)"
            )
            isAuthenticatingBiometrics = false
            h2PortalAuthLogger.notice("authenticateWithBiometrics result succeeded=\(outcome.succeeded) isCanceled=\(outcome.isCanceled) msg=\(outcome.failureMessage ?? "nil", privacy: .private)")
            if outcome.succeeded {
                selectedProfileForLogin = nil
                selectedProfilePassword = ""
                store.signInWithDeviceOwnerAuthentication(profile: profile)
                h2PortalAuthLogger.notice("quickSignIn completed isSignedIn=\(store.isSignedIn)")
                if isModalSwitcher { dismiss() }
            } else {
                let message = outcome.failureMessage ?? "Face ID verification failed. Try again."
                biometricErrorMessage = message
                if selectedProfileForLogin != nil {
                    selectedProfileError = message
                }
            }
        }
    }
}

struct SignInExistingAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var usernameOrEmail: String = ""
    @State private var password: String = ""
    @State private var statusError: String? = nil
    @State private var statusInfo: String? = nil
    @State private var showingBackupImporter: Bool = false
    @State private var isAuthenticatingBiometrics: Bool = false
    @State private var showingTwoFactorPrompt = false
    @State private var forgotPasswordTarget: ForgotPasswordTarget?
    @State private var isReachingCloud = false

    /// An email that isn't on this device can still be a BUDget Cloud account.
    private var isCloudEmail: Bool {
        #if canImport(FirebaseFirestore)
        CloudConfiguration.isAvailable && matchingSavedProfile == nil && CloudArrival.isEmail(usernameOrEmail)
        #else
        false
        #endif
    }

    private var matchingSavedProfile: UserAccountProfile? {
        store.matchingProfile(forUsernameOrEmail: usernameOrEmail)
    }

    private var preferredBiometricProfile: UserAccountProfile? {
        matchingSavedProfile ?? store.activeProfile ?? store.profiles.first
    }

    var body: some View {
        NavigationStack {
            Form {
                if !store.profiles.isEmpty {
                    Section(store.l("Saved Local Accounts")) {
                        ForEach(store.profiles) { profile in
                            let isSelected = matchingSavedProfile?.id == profile.id
                            Button {
                                statusError = nil
                                statusInfo = nil
                                usernameOrEmail = profile.username
                                password = ""
                                if profile.passwordHash.isEmpty && !store.isBiometricLockEnabled {
                                    store.quickSignIn(profile: profile)
                                    dismiss()
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Text(profile.avatarEmoji)
                                        .font(.title3)
                                        .frame(width: 36, height: 36)
                                        .background(profile.themeAccent.primary.opacity(0.22))
                                        .clipShape(Circle())

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(profile.displayName)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(H2Theme.primaryText)
                                        Text("@\(profile.username) • \(store.l(profile.workspaceMode.rawValue))\(profile.email.isEmpty ? "" : " • \(profile.email)")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                    } else {
                                        Image(systemName: profile.passwordHash.isEmpty ? "arrow.right.circle" : "lock.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section {
                    TextField(store.l("Username or Email"), text: $usernameOrEmail)
                        .h2EmailKeyboard()
                        .autocorrectionDisabled(true)
                        .submitLabel(.next)

                    SecureField(store.l("Password / PIN (optional if none set)"), text: $password)
                        .submitLabel(.go)
                        .onSubmit {
                            attemptSignIn()
                        }

                    if let statusError {
                        Text(statusError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if let statusInfo {
                        Text(statusInfo)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }

                    Button("Forgot password?") {
                        if isCloudEmail { sendCloudReset() } else { forgotPasswordTarget = ForgotPasswordTarget(username: usernameOrEmail) }
                    }
                    .disabled(isReachingCloud)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(store.activeAccent.inkHighlight)

                    Button {
                        attemptSignIn()
                    } label: {
                        Group {
                            if isReachingCloud { ProgressView() } else { Text(store.l("Sign In to Account")) }
                        }
                        .font(.headline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(H2Theme.royalPurple)
                    .disabled(isReachingCloud)

                    if NotificationAndSecurityService.canUseBiometrics(),
                       let bioProfile = preferredBiometricProfile {
                        Button {
                            authenticateBiometrics(for: bioProfile)
                        } label: {
                            HStack(spacing: 8) {
                                if isAuthenticatingBiometrics {
                                    ProgressView()
                                } else {
                                    Image(systemName: NotificationAndSecurityService.biometrySystemImage())
                                }
                                Text("\(store.l("Use \(NotificationAndSecurityService.biometryDisplayName())")) • \(bioProfile.displayName)")
                            }
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        .tint(store.activeAccent.inkHighlight)
                        .disabled(isAuthenticatingBiometrics)
                    }
                } header: {
                    Text(store.l("Existing Account Sign In"))
                } footer: {
                    if CloudConfiguration.isAvailable {
                        Text(store.l("New device? Use your BUDget Cloud email & password to bring your budget here."))
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Restore Account from Backup")) {
                    Text("Accounts are saved locally on this device. Import an exported BUDget JSON backup to restore and sign in.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        statusError = nil
                        statusInfo = nil
                        showingBackupImporter = true
                    } label: {
                        Label(store.l("Import Account Backup (.json)"), systemImage: "arrow.down.doc.fill")
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .h2InteractiveKeyboardDismiss()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Sign In to Existing Account"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
            }
            .sheet(isPresented: $showingTwoFactorPrompt) {
                TwoFactorPromptSheet {
                    usernameOrEmail = ""
                    password = ""
                    dismiss()
                }
                .environmentObject(store)
            }
            .sheet(item: $forgotPasswordTarget) { target in
                ForgotPasswordSheet(initialUsername: target.username)
                    .environmentObject(store)
            }
            .fileImporter(
                isPresented: $showingBackupImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                guard case .success(let urls) = result,
                      let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer {
                    if accessing { url.stopAccessingSecurityScopedResource() }
                }
                guard let data = try? Data(contentsOf: url) else {
                    statusError = "Could not read the selected backup file."
                    return
                }
                let outcome = store.restoreAccountBackup(from: data, username: usernameOrEmail, password: password)
                if outcome.success {
                    dismiss()
                } else {
                    statusError = outcome.message
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }

    private func attemptSignIn() {
        statusError = nil
        statusInfo = nil
        let trimmed = usernameOrEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusError = store.l("Enter your username or email.")
            return
        }
        guard let matched = store.matchingProfile(forUsernameOrEmail: trimmed) else {
            if isCloudEmail {
                signInFromCloud(trimmed)
            } else if CloudConfiguration.isAvailable {
                statusError = store.l("That username isn't on this device. Accounts stay where they were made. If you use BUDget Cloud, sign in with its email to bring your budget here.")
            } else if store.profiles.isEmpty {
                statusError = "No account is saved on this device yet. Create an account or import a JSON backup below."
            } else {
                statusError = "No saved account matching \"\(trimmed)\" on this device. Select one above or import a JSON backup below."
            }
            return
        }
        let outcome = store.attemptSignIn(usernameOrEmail: matched.username, password: password)
        switch outcome {
        case .success:
            usernameOrEmail = ""
            password = ""
            dismiss()
        case .needsTwoFactor:
            showingTwoFactorPrompt = true
        default:
            password = ""
            statusError = outcome.message
        }
    }

    private func signInFromCloud(_ email: String) {
        #if canImport(FirebaseFirestore)
        guard !isReachingCloud else { return }
        guard !password.isEmpty else {
            statusError = store.l("Enter your BUDget Cloud password.")
            return
        }
        isReachingCloud = true
        Task {
            defer { isReachingCloud = false }
            do throws(CloudArrival.Problem) {
                try await CloudArrival.signIn(email: email, password: password, store: store)
                usernameOrEmail = ""
                password = ""
                dismiss()
            } catch {
                password = ""
                statusError = store.l(error.message)
                if case .alreadyHere(let username) = error { statusError?.append(" @\(username)") }
            }
        }
        #endif
    }

    private func sendCloudReset() {
        statusError = nil
        statusInfo = nil
        guard let account = CloudAccount(profileID: UUID()) else { return }
        isReachingCloud = true
        Task {
            defer { isReachingCloud = false }
            do throws(CloudAccount.Problem) {
                try await account.sendPasswordReset(email: usernameOrEmail, language: store.appLanguage)
                statusInfo = store.l("If that email has an account, a reset link is on its way.")
            } catch { statusError = store.l(error.message) }
        }
    }

    private func authenticateBiometrics(for profile: UserAccountProfile) {
        guard !isAuthenticatingBiometrics else { return }
        isAuthenticatingBiometrics = true
        statusError = nil

        Task {
            let outcome = await NotificationAndSecurityService.authenticateDetailed(
                reason: "Sign in as \(profile.displayName)"
            )
            isAuthenticatingBiometrics = false
            if outcome.succeeded {
                store.signInWithDeviceOwnerAuthentication(profile: profile)
                dismiss()
            } else {
                statusError = outcome.failureMessage ?? "Face ID verification failed. Try again."
            }
        }
    }
}

struct CreateFreshAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var displayName: String = ""
    @State private var username: String = ""

    @State private var connectsToCurrent = true
    @State private var hasAgreed = false
    @State private var isUnder13 = true
    @AppStorage(SimpleHomeView.enabledKey) private var usesSimpleView = false

    private var isUsernameTaken: Bool {
        let typed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = typed.isEmpty ? displayName.lowercased().replacingOccurrences(of: " ", with: "") : typed
        return !resolved.isEmpty && !store.isUsernameAvailable(resolved)
    }

    /// The account in use, when the new one can be connected to it.
    private var currentAccount: UserAccountProfile? {
        guard store.isSignedIn, role != .kid, role != .employee, let current = store.activeProfile, AppDataStore.canConnect(current) else { return nil }
        return current
    }
    @State private var contact = ContactDetails()

    private var personal: PersonalInfo {
        PersonalInfo(name: displayName, username: username, email: email, phone: contact.phone, birthDate: contact.birthDate)
    }

    private var passwordIsReady: Bool {
        password.isEmpty || PasswordRule.unmet(by: password, personal: personal).isEmpty
    }
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var workspaceMode: WorkspaceMode = .personal
    @State private var role: AccountRole = .personal
    @State private var avatarEmoji: String = "🔮"
    @State private var currency: SupportedCurrency = .cad
    @State private var accent: H2ThemeAccent = .royalPurple
    @State private var includeStarterCategories: Bool = true
    @State private var allowanceString: String = "200"
    @State private var showingCurrencyPicker: Bool = false

    private let avatars = ["👑", "🔮", "💜", "🚀", "💎", "🦁", "🌸", "🎮", "💼", "🏢"]

    private var availableRolesForWorkspace: [AccountRole] {
        switch workspaceMode {
        case .personal:
            return [.personal, .owner]
        case .family:
            return [.owner, .spouse, .parent, .kid, .roommate]
        case .business:
            return [.boss, .manager, .employee]
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile Identity") {
                    TextField("Full Name", text: $displayName)
                    TextField("Username", text: $username)
                        .h2EmailKeyboard()
                    TextField("Email (optional)", text: $email)
                        .h2EmailKeyboard()
                    if isUsernameTaken {
                        Text(store.l("That username is taken. Choose another one."))
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                if let currentAccount {
                    Section {
                        Toggle("\(store.l("Connect to")) @\(currentAccount.username)", isOn: $connectsToCurrent)
                            .tint(accent.primary)
                    } footer: {
                        Text(store.l("Switch between them in one tap from Home or Settings. Each keeps its own budget."))
                    }
                }

                Section {
                    ContactFields(contact: $contact)
                } header: {
                    Text(store.l("Private Details"))
                } footer: {
                    Text(store.l("Optional. Kept only in this iPhone's Keychain. It's never synced, backed up or sent to anyone, including BUDget."))
                }

                Section {
                    SecureField(store.l("Password (optional)"), text: $password)
                        .textContentType(.newPassword)
                    if !password.isEmpty {
                        PasswordRulesView(password: password, personal: personal)
                    }
                } footer: {
                    Text(store.l("Only a scrambled, one-way copy is stored on this device. Nobody can read your password, not even BUDget."))
                }

                Section("Avatar") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(avatars, id: \.self) { emoji in
                                Text(emoji)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(avatarEmoji == emoji ? accent.primary.opacity(0.35) : H2Theme.obsidianElevated)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(avatarEmoji == emoji ? accent.inkHighlight : .clear, lineWidth: 2))
                                    .onTapGesture { avatarEmoji = emoji }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section(store.l("Account Type, Role & Language")) {
                    Picker(store.l("Account Type"), selection: $workspaceMode) {
                        ForEach(WorkspaceMode.allCases) { mode in
                            Label(store.l(mode.rawValue), systemImage: mode.iconName).tag(mode)
                        }
                    }
                    .onChange(of: workspaceMode) { _, newMode in
                        if !availableRolesForWorkspace.contains(role) {
                            role = availableRolesForWorkspace.first ?? .personal
                        }
                        if newMode == .business && avatarEmoji == "🔮" {
                            avatarEmoji = "💼"
                        }
                    }

                    Picker("Role", selection: $role) {
                        ForEach(availableRolesForWorkspace) { r in
                            Label(store.l(r.rawValue), systemImage: r.iconName).tag(r)
                        }
                    }

                    if role == .kid || role == .employee {
                        HStack {
                            Text(role == .employee ? store.l("Spending Cap") : "Monthly Allowance Cap")
                            Spacer()
                            TextField("200", text: $allowanceString)
                                .h2DecimalKeyboard()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                        }
                    }

                    if role == .kid { Toggle(store.l("Under 13 (Kids View)"), isOn: $isUnder13).tint(accent.primary) }
                    Toggle(store.l("Simple View: bigger text & buttons"), isOn: $usesSimpleView).tint(accent.primary)

                    Picker(store.l("App Language"), selection: $store.appLanguage) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text("\(lang.flagEmoji) \(lang.nativeDisplayName)").tag(lang)
                        }
                    }

                    Picker(store.l("Theme Mode"), selection: $store.appearanceMode) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Label(store.l(mode.rawValue), systemImage: mode.iconName).tag(mode)
                        }
                    }
                }

                Section("Currency & Theme Glow") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Currency")
                            Spacer()
                            Button {
                                showingCurrencyPicker = true
                            } label: {
                                HStack(spacing: 4) {
                                    Text("\(currency.flagEmoji) \(currency.rawValue)")
                                        .font(.subheadline.bold())
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.bold())
                                }
                                .foregroundStyle(accent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }

                        H2PinnedCurrencyBar(
                            selection: $currency,
                            accent: accent,
                            onOpenAllCurrencies: { showingCurrencyPicker = true }
                        )
                    }
                    .padding(.vertical, 2)

                    Picker("Theme Glow", selection: $accent) {
                        ForEach(H2ThemeAccent.allCases) { a in
                            Text(H2L10n.t(a.rawValue)).tag(a)
                        }
                    }

                    Toggle("Include Clean Starter Categories", isOn: $includeStarterCategories)
                        .tint(accent.primary)
                }

                AgreementSection(hasAgreed: $hasAgreed)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: accent))
            .navigationTitle(store.l("Create Fresh Account"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create & Enter") {
                        let connected = connectsToCurrent ? currentAccount?.id : nil
                        let isFirst = store.profiles.isEmpty
                        let account = store.createFreshAccount(
                            displayName: displayName,
                            username: username,
                            email: email,
                            password: password,
                            role: role,
                            workspaceMode: workspaceMode,
                            avatarEmoji: avatarEmoji,
                            currency: currency,
                            themeAccent: accent,
                            includeStarterCategories: includeStarterCategories,
                            monthlyAllowanceCap: (role == .kid || role == .employee) ? (Double(allowanceString) ?? 200) : nil
                        )
                        contact.save(for: account.id)
                        AgreementSection.record(for: account.id)
                        if role == .kid { KidsHomeView.setUnder13(isUnder13, for: [account.id]) }
                        if isFirst { UserDefaults.standard.set(true, forKey: WelcomeGuide.pendingKey) }
                        if let connected { store.connectAccounts(connected, account.id) }
                        dismiss()
                    }
                    .disabled(!hasAgreed || displayName.trimmingCharacters(in: .whitespaces).isEmpty || isUsernameTaken || !passwordIsReady)
                }
            }
            .sheet(isPresented: $showingCurrencyPicker) {
                H2CurrencyPickerSheet(selection: $currency, accent: accent, preferredScheme: store.preferredColorScheme)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.activeAppLocale)
        .environment(\.layoutDirection, store.activeLayoutDirection)
    }
}
