import SwiftUI

/// A profile whose BUDget Cloud account is about to be deleted.
struct CloudDeletionTarget: Identifiable {
    let id: UUID
}

extension AppDataStore {
    /// True when deleting this profile from the device would leave a BUDget Cloud account behind.
    func hasCloudAccount(_ profileID: UUID) -> Bool {
        #if canImport(FirebaseFirestore)
        cloudLinks[profileID] != nil || CloudAccount.hasSession(profileID: profileID)
        #else
        false
        #endif
    }
}

extension View {
    /// Shows the cloud account deletion for `target`. Once it has finished and closed, `deleteProfile` runs.
    func cloudAccountDeletion(for target: Binding<CloudDeletionTarget?>, thenDeleteProfile deleteProfile: @escaping (UUID) -> Void) -> some View {
        modifier(CloudAccountDeletionSheet(target: target, deleteProfile: deleteProfile))
    }
}

private struct CloudAccountDeletionSheet: ViewModifier {
    @EnvironmentObject private var store: AppDataStore
    @Binding var target: CloudDeletionTarget?
    let deleteProfile: (UUID) -> Void
    @State private var finished: UUID?

    func body(content: Content) -> some View {
        #if canImport(FirebaseFirestore)
        content.sheet(item: $target, onDismiss: {
            // The profile goes only after the cloud account is gone. Cancelling keeps both.
            if let finished { deleteProfile(finished) }
            finished = nil
        }) { target in
            if let account = CloudAccount(profileID: target.id) {
                DeleteCloudAccountView(account: account, store: store) { finished = target.id }
                    .environmentObject(store)
                    .preferredColorScheme(store.preferredColorScheme)
                    .environment(\.locale, store.activeAppLocale)
                    .environment(\.layoutDirection, store.activeLayoutDirection)
            }
        }
        #else
        content
        #endif
    }
}

#if canImport(FirebaseFirestore)

/// Asks for the BUDget Cloud password, then deletes the cloud account step by step.
struct DeleteCloudAccountView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var deletion: CloudAccountDeletion
    @State private var email = ""
    @State private var password = ""
    /// Runs after the person taps Done on the success screen.
    var onFinished: () -> Void = {}

    init(account: CloudAccount, store: AppDataStore, onFinished: @escaping () -> Void = {}) {
        _deletion = StateObject(wrappedValue: CloudAccountDeletion(account: account, store: store))
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                Form {
                    if deletion.phase == .finished {
                        finished
                    } else {
                        warning
                        if !deletion.onlyDeviceStepLeft { passwordFields }
                        progress
                        actions
                    }
                }
                .h2HideScrollBackground()
                .h2InteractiveKeyboardDismiss()
            }
            .navigationTitle(store.l("Delete BUDget Cloud account"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: deletion.phase == .finished ? .confirmationAction : .cancellationAction) {
                    Button(store.l(deletion.phase == .finished ? "Done" : "Cancel")) {
                        let didFinish = deletion.phase == .finished
                        dismiss()
                        if didFinish { onFinished() }
                    }
                    .disabled(deletion.isWorking)
                }
            }
        }
        .interactiveDismissDisabled(deletion.isWorking || deletion.phase == .finished)
    }

    private var warning: some View {
        Section {
            Label(store.l("This can't be undone"), systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.red)
            Text(store.l("This permanently deletes your BUDget Cloud account and everything saved in it, on every device and on the web."))
            Text(store.l("The budget on this device stays. Save a backup first if you want a copy."))
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var passwordFields: some View {
        Section {
            if deletion.needsEmail {
                TextField(store.l("Email"), text: $email)
                    .h2EmailKeyboard()
                    .autocorrectionDisabled()
                    #if os(iOS) || os(visionOS)
                    .textContentType(.username)
                    #endif
                    .environment(\.layoutDirection, .leftToRight)
            } else if let current = deletion.account.email {
                LabeledContent(store.l("Signed in as")) {
                    Text(current).environment(\.layoutDirection, .leftToRight)
                }
            }
            SecureField(store.l("BUDget Cloud password"), text: $password)
                #if os(iOS) || os(visionOS)
                .textContentType(.password)
                #endif
                .environment(\.layoutDirection, .leftToRight)
                .disabled(deletion.isWorking)
        } footer: {
            Text(store.l("Enter the password for your BUDget Cloud account, not this profile's password."))
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    @ViewBuilder
    private var progress: some View {
        if deletion.phase != .ready {
            Section {
                ForEach(CloudAccountDeletion.Step.allCases, id: \.self) { step in
                    HStack {
                        Text(store.l(step.title))
                        Spacer()
                        stepIcon(step)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
                if case .failed(_, let message) = deletion.phase {
                    Text(store.l(message))
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Text(store.l("Syncing stays off until this finishes. Your budget on this device is safe."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .listRowBackground(H2Theme.obsidianSurface)
        }
    }

    @ViewBuilder
    private func stepIcon(_ step: CloudAccountDeletion.Step) -> some View {
        switch deletion.phase {
        case .working(let current) where current == step:
            ProgressView()
        case .working(let current) where step < current:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel(store.l("Done"))
        case .failed(let current, _) where current == step:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red).accessibilityLabel(store.l("Failed"))
        case .failed(let current, _) where step < current:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel(store.l("Done"))
        default:
            Image(systemName: "circle").foregroundStyle(.secondary)
        }
    }

    private var actions: some View {
        Section {
            Button(role: .destructive) {
                Task { await deletion.delete(email: email, password: password) }
            } label: {
                HStack {
                    Text(store.l(isRetry ? "Try again" : "Delete permanently")).bold()
                    if deletion.isWorking { Spacer(); ProgressView() }
                }
            }
            .disabled(!canDelete)
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var finished: some View {
        Section {
            Label(store.l("Your BUDget Cloud account was deleted."), systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.green)
            Text(store.l("Your budget is still on this device."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var isRetry: Bool {
        if case .failed = deletion.phase { true } else { false }
    }

    private var canDelete: Bool {
        guard !deletion.isWorking else { return false }
        if deletion.onlyDeviceStepLeft { return true }
        if deletion.needsEmail && email.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        return !password.isEmpty
    }
}
#endif
