import SwiftUI
import os

private let h2PortalAuthLogger = Logger(subsystem: "ca.sheridancollege.BudgetApp", category: "AuthPortal")

struct AuthPortalView: View {
    @EnvironmentObject var store: AppDataStore
    @State private var selectedProfileForLogin: UserAccountProfile?
    @State private var usernameInput: String = ""
    @State private var passwordInput: String = ""
    @State private var errorMessage: String?
    @State private var showingCreateAccount = false
    @State private var showingManualForm = false
    @State private var isAuthenticatingBiometrics = false
    @State private var biometricErrorMessage: String? = nil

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
                        Image("AppLogo")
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
                                                    .overlay(Circle().stroke(profile.themeAccent.highlight.opacity(0.5), lineWidth: 1))
                                            )

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(profile.displayName)
                                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                                    .foregroundStyle(H2Theme.primaryText)

                                                Text(store.l(profile.role.rawValue).uppercased())
                                                    .font(.system(size: 9, weight: .black, design: .rounded))
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 3)
                                                    .background(profile.themeAccent.primary.opacity(0.24))
                                                    .foregroundStyle(profile.themeAccent.inkHighlight)
                                                    .clipShape(Capsule())
                                            }

                                            Text("@\(profile.username) • \(profile.currency.rawValue) \(store.l(profile.workspaceMode.rawValue)) Vault")
                                                .font(.system(size: 12, design: .rounded))
                                                .foregroundStyle(.secondary)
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
                                    passwordInput = ""
                                    errorMessage = nil
                                }
                                .font(.caption)
                                .foregroundStyle(store.activeAccent.inkHighlight)
                            }

                            SecureField("Enter Password or PIN", text: $passwordInput)
                                .padding(12)
                                .background(H2Theme.obsidianElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(H2Theme.primaryText)

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }

                            Button {
                                if store.signIn(usernameOrEmail: target.username, password: passwordInput) {
                                    selectedProfileForLogin = nil
                                    passwordInput = ""
                                    errorMessage = nil
                                    biometricErrorMessage = nil
                                } else {
                                    errorMessage = "Incorrect password or PIN."
                                }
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

                    // Actions: Use Face ID, Create Account & Manual Sign In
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
                                    Text("\(store.l("Use \(NotificationAndSecurityService.biometryDisplayName())")) • \(preferredProfile.displayName)")
                                        .lineLimit(1)
                                }
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .foregroundStyle(H2Theme.primaryText)
                                .background(H2Theme.obsidianSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(store.activeAccent.highlight.opacity(0.6), lineWidth: 1.2)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(isAuthenticatingBiometrics)
                        }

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

                        if !store.profiles.isEmpty {
                            Button {
                                withAnimation { showingManualForm.toggle() }
                            } label: {
                                Text(showingManualForm ? store.l("Hide Username Login") : store.l("Sign In with Username / Email"))
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !store.profiles.isEmpty && showingManualForm {
                        VStack(spacing: 10) {
                            TextField("Username or Email", text: $usernameInput)
                                .h2EmailKeyboard()
                                .padding(12)
                                .background(H2Theme.obsidianElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            SecureField("Password (optional if none set)", text: $passwordInput)
                                .padding(12)
                                .background(H2Theme.obsidianElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }

                            Button("Authenticate") {
                                if !store.signIn(usernameOrEmail: usernameInput, password: passwordInput) {
                                    errorMessage = "Account not found or invalid password."
                                } else {
                                    errorMessage = nil
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(H2Theme.royalPurple)
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 18)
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
        .sheet(isPresented: $showingCreateAccount) {
            CreateFreshAccountSheet()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .environment(\.locale, store.activeAppLocale)
                .environment(\.layoutDirection, store.activeLayoutDirection)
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
            }
        } else {
            withAnimation {
                selectedProfileForLogin = profile
                passwordInput = ""
                errorMessage = nil
            }
        }
    }

    private func authenticateWithBiometrics(for profile: UserAccountProfile) {
        h2PortalAuthLogger.notice("authenticateWithBiometrics called isAuthenticating=\(isAuthenticatingBiometrics) profile=\(profile.username, privacy: .private)")
        guard !isAuthenticatingBiometrics else { return }
        isAuthenticatingBiometrics = true
        biometricErrorMessage = nil
        errorMessage = nil

        Task {
            let outcome = await NotificationAndSecurityService.authenticateDetailed(
                reason: "Sign in as \(profile.displayName)"
            )
            isAuthenticatingBiometrics = false
            h2PortalAuthLogger.notice("authenticateWithBiometrics result succeeded=\(outcome.succeeded) isCanceled=\(outcome.isCanceled) msg=\(outcome.failureMessage ?? "nil", privacy: .private)")
            if outcome.succeeded {
                selectedProfileForLogin = nil
                passwordInput = ""
                store.quickSignIn(profile: profile)
                h2PortalAuthLogger.notice("quickSignIn completed isSignedIn=\(store.isSignedIn)")
            } else {
                let message = outcome.failureMessage ?? "Face ID verification failed. Try again."
                biometricErrorMessage = message
                if selectedProfileForLogin != nil {
                    errorMessage = message
                }
            }
        }
    }
}

struct CreateFreshAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var displayName: String = ""
    @State private var username: String = ""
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
            return [.owner, .spouse, .kid, .roommate]
        case .business:
            return [.boss, .manager, .employee]
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile Identity") {
                    TextField("Full Name (e.g. Sarah)", text: $displayName)
                    TextField("Username (e.g. sarah)", text: $username)
                        .h2EmailKeyboard()
                    TextField("Email (optional)", text: $email)
                        .h2EmailKeyboard()
                    SecureField("Password / PIN (optional)", text: $password)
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
                                    .overlay(Circle().stroke(avatarEmoji == emoji ? accent.highlight : .clear, lineWidth: 2))
                                    .onTapGesture { avatarEmoji = emoji }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Workspace Mode, Role & Language") {
                    Picker(store.l("Workspace Mode"), selection: $workspaceMode) {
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
                            Text(a.rawValue).tag(a)
                        }
                    }

                    Toggle("Include Clean Starter Categories", isOn: $includeStarterCategories)
                        .tint(accent.primary)
                }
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
                        _ = store.createFreshAccount(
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
                        dismiss()
                    }
                    .disabled(displayName.trimmingCharacters(in: .whitespaces).isEmpty)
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
