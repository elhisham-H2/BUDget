import SwiftUI

/// Optional sign-in to BUDget Cloud for the current profile.
struct CloudAccountView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var account: CloudAccount
    #if canImport(FirebaseFirestore)
    @ObservedObject private var sync = CloudSyncController.shared
    #endif
    @State private var isSigningOut = false

    @State private var isCreating = false
    @State private var email = ""
    @State private var password = ""
    @State private var message: String?
    @State private var messageIsError = false
    @State private var isBusy = false

    init(account: CloudAccount) {
        _account = StateObject(wrappedValue: account)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                Form {
                    if let userID = account.userID {
                        signedIn
                        #if canImport(FirebaseFirestore)
                        if store.cloudLinks[account.profileID] == userID {
                            if let session = sync.session { CloudSyncStatusView(session: session) }
                        } else if let database = CloudDatabase(profileID: account.profileID, userID: userID) {
                            CloudUploadView(database: database, profileID: account.profileID, userID: userID).id(userID)
                        }
                        #endif
                    } else {
                        signInForm
                    }
                }
                .h2HideScrollBackground()
                .h2InteractiveKeyboardDismiss()
            }
            .navigationTitle(store.l("BUDget Cloud"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private var signedIn: some View {
        Section {
            LabeledContent(store.l("Signed in as")) {
                Text(account.email ?? "").environment(\.layoutDirection, .leftToRight)
            }
            Button(role: .destructive) {
                if isLinked { isSigningOut = true } else { signOut() }
            } label: {
                Label(store.l("Sign out of BUDget Cloud"), systemImage: "rectangle.portrait.and.arrow.right")
            }
            .alert(store.l("Stop syncing and sign out?"), isPresented: $isSigningOut) {
                Button(store.l("Sign out"), role: .destructive, action: signOut)
                Button(store.l("Cancel"), role: .cancel) {}
            } message: {
                Text(store.l("Your budget stays on this device and in the cloud. Changes still waiting to sync won't reach the cloud."))
            }
            status
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var isLinked: Bool { store.cloudLinks[account.profileID] != nil }

    private func signOut() {
        message = nil
        do {
            try account.signOut()
            store.onCloudUnlink?(account.profileID)
        } catch { show(error) }
    }

    @ViewBuilder
    private var signInForm: some View {
        Section {
            TextField(store.l("Email"), text: $email)
                .h2EmailKeyboard()
                .autocorrectionDisabled()
                #if os(iOS) || os(visionOS)
                .textContentType(.username)
                #endif
                .environment(\.layoutDirection, .leftToRight)
            SecureField(store.l("Password"), text: $password)
                #if os(iOS) || os(visionOS)
                .textContentType(isCreating ? .newPassword : .password)
                #endif
                .environment(\.layoutDirection, .leftToRight)
                .submitLabel(.go)
                .onSubmit(submit)
            status
        } footer: {
            if isCreating {
                Text(store.l("Use at least 10 characters."))
            } else {
                Text(store.l("Use the same account as the BUDget web app. It's separate from this profile's password."))
            }
        }
        .listRowBackground(H2Theme.obsidianSurface)

        Section {
            Button(action: submit) {
                HStack {
                    Text(store.l(isCreating ? "Create account" : "Sign in")).bold()
                    if isBusy { Spacer(); ProgressView() }
                }
            }
            .disabled(!canSubmit)

            Button(store.l(isCreating ? "I already have an account" : "Create a new account")) {
                isCreating.toggle()
                message = nil
            }
            .disabled(isBusy)

            if !isCreating {
                Button(store.l("Forgot password?")) {
                    perform(success: "If that email has an account, a reset link is on its way.") {
                        try await account.sendPasswordReset(email: email, language: store.appLanguage)
                    }
                }
                .disabled(isBusy || trimmedEmail.isEmpty)
            }
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    @ViewBuilder
    private var status: some View {
        if let message {
            Text(store.l(message))
                .font(.footnote)
                .foregroundStyle(messageIsError ? Color.red : Color.green)
        }
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSubmit: Bool { !isBusy && !trimmedEmail.isEmpty && !password.isEmpty }

    private func submit() {
        guard canSubmit else { return }
        perform {
            if isCreating {
                try await account.signUp(email: email, password: password)
            } else {
                try await account.signIn(email: email, password: password)
            }
            password = ""
            #if canImport(FirebaseFirestore)
            CloudSyncController.shared.refresh()
            #endif
        }
    }

    private func perform(success: String? = nil, _ work: @escaping () async throws -> Void) {
        isBusy = true
        message = nil
        Task {
            defer { isBusy = false }
            do {
                try await work()
                message = success
                messageIsError = false
            } catch {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        message = ((error as? CloudAccount.Problem) ?? .failed).message
        messageIsError = true
    }
}
