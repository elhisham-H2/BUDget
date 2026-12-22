import SwiftUI

struct AuthPortalView: View {
    @EnvironmentObject var store: AppDataStore
    @State private var selectedProfileForLogin: UserAccountProfile?
    @State private var usernameInput: String = ""
    @State private var passwordInput: String = ""
    @State private var errorMessage: String?
    @State private var showingCreateAccount = false
    @State private var showingManualForm = false

    var body: some View {
        ZStack {
            H2Theme.obsidianBackdrop(accent: store.activeAccent)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    Spacer(minLength: 18)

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

                        Text("H² Finance")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.white, H2Theme.orchidGlow],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )

                        Text("SELECT ACCOUNT OR CREATE FRESH VAULT")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(H2Theme.orchidGlow.opacity(0.85))
                            .kerning(1.8)
                    }

                    // Existing Accounts Vaults
                    VStack(alignment: .leading, spacing: 12) {
                        Text("SAVED PROFILES")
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
                                                .foregroundStyle(.white)

                                            Text(profile.role.rawValue.uppercased())
                                                .font(.system(size: 9, weight: .black, design: .rounded))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 3)
                                                .background(profile.themeAccent.primary.opacity(0.3))
                                                .foregroundStyle(profile.themeAccent.highlight)
                                                .clipShape(Capsule())
                                        }

                                        Text(
                                            profile.isSeededWithBlueprint
                                            ? "@\(profile.username) • Blueprint & Wallet Synced"
                                            : "@\(profile.username) • \(profile.currency.rawValue) Personal Vault"
                                        )
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: profile.passwordHash.isEmpty ? "arrow.right.circle.fill" : "lock.fill")
                                        .font(.title3)
                                        .foregroundStyle(profile.themeAccent.highlight)
                                }
                                .padding(14)
                                .h2ObsidianCard(cornerRadius: 20, accent: profile.themeAccent, glow: 0.22)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Password Prompt when selecting a protected account
                    if let target = selectedProfileForLogin {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Unlock \(target.displayName)")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Button("Cancel") {
                                    selectedProfileForLogin = nil
                                    passwordInput = ""
                                    errorMessage = nil
                                }
                                .font(.caption)
                                .foregroundStyle(H2Theme.orchidGlow)
                            }

                            SecureField("Enter Password or PIN", text: $passwordInput)
                                .padding(12)
                                .background(H2Theme.obsidianElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.white)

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
                                } else {
                                    errorMessage = "Incorrect password or PIN."
                                }
                            } label: {
                                Text("Sign In to Vault")
                                    .font(.headline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(H2Theme.royalPurple)
                        }
                        .padding(16)
                        .h2ObsidianCard(cornerRadius: 20, glow: 0.25)
                    }

                    // Actions: Create Fresh Account & Manual Sign In
                    VStack(spacing: 12) {
                        Button {
                            showingCreateAccount = true
                        } label: {
                            Label("Create Fresh Account", systemImage: "person.badge.plus")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .foregroundStyle(.white)
                                .background(H2Theme.accentGradient())
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .shadow(color: H2Theme.royalPurple.opacity(0.45), radius: 14, x: 0, y: 6)
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation { showingManualForm.toggle() }
                        } label: {
                            Text(showingManualForm ? "Hide Username Login" : "Sign In with Username / Email")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(H2Theme.orchidGlow)
                        }
                        .buttonStyle(.plain)
                    }

                    if showingManualForm {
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

                    // Cross-Device Sync Status Pill
                    HStack(spacing: 8) {
                        Image(systemName: "icloud.and.arrow.up.fill")
                            .foregroundStyle(H2Theme.orchidGlow)
                        Text("Encrypted SQLite • iCloud • Watch • Mac • TV Sync")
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
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingCreateAccount) {
            CreateFreshAccountSheet()
                .environmentObject(store)
        }
    }

    private func handleProfileTap(_ profile: UserAccountProfile) {
        if profile.passwordHash.isEmpty {
            if store.isBiometricLockEnabled {
                Task {
                    let ok = await NotificationAndSecurityService.authenticateUser(reason: "Sign in as \(profile.displayName)")
                    if ok {
                        store.quickSignIn(profile: profile)
                    }
                }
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
}

struct CreateFreshAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var displayName: String = ""
    @State private var username: String = ""
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var role: AccountRole = .personal
    @State private var avatarEmoji: String = "🔮"
    @State private var currency: SupportedCurrency = .cad
    @State private var accent: H2ThemeAccent = .royalPurple
    @State private var includeStarterCategories: Bool = true
    @State private var allowanceString: String = "200"

    private let avatars = ["👑", "🔮", "💜", "🚀", "💎", "🦁", "🌸", "🎮", "🎓", "🏦"]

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
                                    .background(avatarEmoji == emoji ? accent.primary.opacity(0.35) : Color.white.opacity(0.06))
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(avatarEmoji == emoji ? accent.highlight : .clear, lineWidth: 2))
                                    .onTapGesture { avatarEmoji = emoji }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Account Role & Preferences") {
                    Picker("Role", selection: $role) {
                        ForEach(AccountRole.allCases) { r in
                            Label(r.rawValue, systemImage: r.iconName).tag(r)
                        }
                    }

                    if role == .kid {
                        HStack {
                            Text("Monthly Allowance Cap")
                            Spacer()
                            TextField("200", text: $allowanceString)
                                .h2DecimalKeyboard()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                        }
                    }

                    Picker("Currency", selection: $currency) {
                        ForEach(SupportedCurrency.allCases) { c in
                            Text("\(c.rawValue) (\(c.symbolPrefix))").tag(c)
                        }
                    }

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
            .navigationTitle("Create Fresh Account")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create & Enter") {
                        _ = store.createFreshAccount(
                            displayName: displayName,
                            username: username,
                            email: email,
                            password: password,
                            role: role,
                            avatarEmoji: avatarEmoji,
                            currency: currency,
                            themeAccent: accent,
                            includeStarterCategories: includeStarterCategories,
                            monthlyAllowanceCap: role == .kid ? (Double(allowanceString) ?? 200) : nil
                        )
                        dismiss()
                    }
                    .disabled(displayName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
