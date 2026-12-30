#if canImport(FirebaseFirestore)
import SwiftUI
import UniformTypeIdentifiers

/// The steps for a first upload: check, save a backup, confirm, upload.
struct CloudUploadView: View {
    @EnvironmentObject private var store: AppDataStore
    @StateObject private var uploader: CloudUploader

    @State private var backup: BackupFile?
    @State private var isSavingBackup = false
    @State private var hasBackup = false
    @State private var backupFailed = false
    @State private var isConfirming = false

    private let profileID: UUID
    private let userID: String

    init(database: CloudDatabase, profileID: UUID, userID: String) {
        self.profileID = profileID
        self.userID = userID
        _uploader = StateObject(wrappedValue: CloudUploader(target: database))
    }

    var body: some View {
        Section {
            if store.workspaceMode == .personal {
                content
            } else {
                Text(store.l("Only personal budgets can be uploaded. Family and business budgets stay on this device."))
            }
        } header: {
            Text(store.l("Sync this budget"))
        } footer: {
            Text(store.l("Copies your budget to the cloud, then keeps this device, the web and Android the same."))
        }
        .listRowBackground(H2Theme.obsidianSurface)
        .interactiveDismissDisabled(uploader.isBusy)

        CloudDeviceOnlySection()
    }

    @ViewBuilder
    private var content: some View {
        switch uploader.phase {
        case .idle:
            Button(store.l("See what will upload"), action: check)
        case .checking:
            LabeledContent(store.l("Checking the cloud…")) { ProgressView() }
        case .ready(let preview):
            details(preview)
        case .uploading(let done, let total):
            ProgressView(value: Double(done), total: Double(max(total, 1))) {
                Text("\(store.l("Uploading…")) \(done)/\(total)")
            }
        case .finished(let added):
            Label(store.l("Upload finished"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            LabeledContent(store.l("Items added"), value: "\(added)")
        case .stopped(let problem):
            Text(store.l(problem.message)).foregroundStyle(.red)
            Button(store.l("Check again"), action: check)
        }
    }

    @ViewBuilder
    private func details(_ preview: CloudUploadPreview) -> some View {
        LabeledContent(store.l("Profile"), value: store.activeProfile?.displayName ?? "")
        ForEach(CloudKind.allCases, id: \.self) { kind in
            let count = preview.toAdd(kind).count
            if count > 0 { LabeledContent(store.l(kind.title), value: "\(count)") }
        }
        if preview.alreadyThereCount > 0 {
            LabeledContent(store.l("Already in the cloud"), value: "\(preview.alreadyThereCount)")
        }
        if !preview.plan.issues.isEmpty {
            DisclosureGroup("\(store.l("Skipped or changed to fit")): \(preview.plan.issues.count)") {
                ForEach(Array(preview.plan.issues.enumerated()), id: \.offset) { _, issue in
                    VStack(alignment: .leading) {
                        Text(issue.name.isEmpty ? store.l(issue.kind.title) : issue.name)
                        Text(describe(issue.problem)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }

        if !preview.currencyMatches {
            Text(store.l("This cloud account uses a different currency, so this budget can't be added to it. Sign out and use another account."))
                .foregroundStyle(.red)
        } else {
            if !preview.needsProfile || preview.otherCloudCount > 0 {
                Text(store.l("This cloud account already has a budget. The two will be combined, so similar items may appear twice."))
                    .font(.footnote)
                    .foregroundStyle(H2Theme.notice)
                if preview.otherCloudCount > 0 {
                    LabeledContent(store.l("In the cloud but not on this device"), value: "\(preview.otherCloudCount)")
                }
            }
            if preview.differenceCount > 0 {
                LabeledContent(store.l("Will change here to match the cloud"), value: "\(preview.differenceCount)").foregroundStyle(H2Theme.notice)
            }
            Button {
                backup = store.exportBackupJSON().map { BackupFile(data: $0) }
                backupFailed = backup == nil
                isSavingBackup = backup != nil
            } label: {
                Label(store.l(hasBackup ? "Backup saved" : "Save a backup first"), systemImage: hasBackup ? "checkmark.circle.fill" : "square.and.arrow.down")
            }
            .fileExporter(isPresented: $isSavingBackup, document: backup, contentType: .json, defaultFilename: "BUDget backup") { result in
                switch result {
                case .success: (hasBackup, backupFailed) = (true, false)
                case .failure: backupFailed = true
                }
                backup = nil
            }
            if backupFailed { Text(store.l("The backup wasn't saved. Try again.")).foregroundStyle(.red) }

            Button {
                isConfirming = true
            } label: {
                Label("\(store.l("Upload and sync")) (\(preview.addCount))", systemImage: "icloud.and.arrow.up").bold()
            }
            .disabled(!hasBackup)
            .opacity(hasBackup ? 1 : 0.4)
            .alert(store.l("Upload and sync this budget?"), isPresented: $isConfirming) {
                Button(store.l("Upload and sync")) {
                    Task {
                        await uploader.upload(preview)
                        if case .finished = uploader.phase { CloudSyncController.shared.connect(profileID: profileID, userID: userID) }
                    }
                }
                Button(store.l("Cancel"), role: .cancel) {}
            } message: {
                Text("\(store.activeProfile?.displayName ?? "")\n\(store.l("Items to add")): \(preview.addCount)")
            }
        }
    }

    private func describe(_ problem: CloudMigration.Issue.Problem) -> String {
        switch problem {
        case .skipped(let reason): "\(store.l("Not uploaded")): \(reason)"
        case .adjusted(let field): "\(store.l("Changed to fit")): \(field)"
        }
    }

    private func check() {
        guard let profile = store.activeProfile, let ledger = store.currentBundleSnapshot() else { return }
        hasBackup = false
        Task { await uploader.check(CloudMigration.plan(profile: profile, ledger: ledger, language: store.appLanguage)) }
    }
}

extension CloudKind {
    /// Pass this through `AppDataStore.l(_:)` before showing it.
    var title: String {
        switch self {
        case .categories: "Categories"
        case .transactions: "Transactions"
        case .bills: "Bills"
        case .incomeSources: "Income sources"
        case .debts: "Debts"
        case .savingsGoals: "Savings Goals"
        case .cards: "Cards"
        case .jobs: "Jobs"
        case .payEntries: "Pay"
        case .taxCosts: "Tax costs"
        case .freeTrials: "Free trials"
        case .receipts: "Receipt details"
        case .fillUps: "Gas fill-ups"
        case .carServices: "Car services"
        case .hangouts: "Hangout plans"
        }
    }
}

private struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
#endif
