import SwiftUI
import UniformTypeIdentifiers

/// Keeps a locked copy of the budget in a folder the person picks, such as one in iCloud Drive.
/// It's encrypted before it leaves the device. Without the backup password nobody can open it.
@MainActor
enum CloudBackup {
    enum Problem: LocalizedError {
        case folderMissing, nothingToSave, noPassword, noBackup

        var errorDescription: String? {
            switch self {
            case .folderMissing: "BUDget can't open that folder any more. Choose it again."
            case .nothingToSave: "This budget is empty, so the last backup was left as it is."
            case .noPassword: "Turn backups off & on again to set the password."
            case .noBackup: "There's no backup for this account in that folder yet."
            }
        }
    }

    private static func key(_ name: String, _ id: UUID) -> String { "h2_backup_\(name)_\(id.uuidString)" }
    private static func secret(_ id: UUID) -> String { "backup-\(id.uuidString)" }

    static func isOn(_ id: UUID) -> Bool { UserDefaults.standard.data(forKey: key("folder", id)) != nil }
    static func lastSaved(_ id: UUID) -> Date? { UserDefaults.standard.object(forKey: key("date", id)) as? Date }

    static func turnOn(folder: URL, password: String, for id: UUID) throws {
        let isOpen = folder.startAccessingSecurityScopedResource()
        defer { if isOpen { folder.stopAccessingSecurityScopedResource() } }
        #if os(macOS)
        let bookmark = try folder.bookmarkData(options: .withSecurityScope)
        #else
        let bookmark = try folder.bookmarkData()
        #endif
        guard password.count >= 8 else { throw EncryptedBackupEnvelope.EnvelopeError.passwordTooShort }
        guard PrivateKeychain.write(Data(password.utf8), secret(id)) else { throw Problem.noPassword }
        UserDefaults.standard.set(bookmark, forKey: key("folder", id))
    }

    /// Forgets the folder & password. The file already saved stays where it is.
    static func turnOff(_ id: UUID) {
        PrivateKeychain.delete(secret(id))
        for name in ["folder", "date"] { UserDefaults.standard.removeObject(forKey: key(name, id)) }
    }

    /// Runs when the app is left, at most once an hour.
    static func saveIfDue(_ store: AppDataStore, now: Date = Date()) async {
        guard store.isSignedIn, let id = store.activeProfileId, isOn(id), now.timeIntervalSince(lastSaved(id) ?? .distantPast) > 3_600 else { return }
        #if os(iOS)
        let task = UIApplication.shared.beginBackgroundTask(withName: "BUDget backup")
        defer { UIApplication.shared.endBackgroundTask(task) }
        #endif
        try? await save(store)
    }

    static func save(_ store: AppDataStore) async throws {
        guard let id = store.activeProfileId, let name = store.activeProfile?.username else { return }
        // A budget that was just erased must never replace a good backup.
        guard store.hasSomethingToBackUp else { throw Problem.nothingToSave }
        guard let password = PrivateKeychain.read(secret(id)).map({ String(decoding: $0, as: UTF8.self) }) else { throw Problem.noPassword }
        guard let plain = store.exportBackupJSON() else { throw Problem.nothingToSave }
        let folder = try folder(for: id)
        let file = fileName(name)
        try await Task.detached {
            let sealed = try EncryptedBackupEnvelope.seal(plain, password: password)
            try inside(folder) { try coordinate(folder.appendingPathComponent(file), writing: true) { try sealed.write(to: $0, options: .atomic) } }
        }.value
        UserDefaults.standard.set(Date(), forKey: key("date", id))
    }

    /// The locked file, ready to open with its password.
    static func read(_ store: AppDataStore) async throws -> Data {
        guard let id = store.activeProfileId, let name = store.activeProfile?.username else { throw Problem.noBackup }
        let folder = try folder(for: id)
        let file = fileName(name)
        return try await Task.detached {
            var data: Data?
            try? inside(folder) { try coordinate(folder.appendingPathComponent(file), writing: false) { data = try Data(contentsOf: $0) } }
            guard let data else { throw Problem.noBackup }
            return data
        }.value
    }

    static func fileName(_ username: String) -> String { "BUDget backup (\(username.filter { $0.isLetter || $0.isNumber })).json" }

    private static func folder(for id: UUID) throws -> URL {
        guard let bookmark = UserDefaults.standard.data(forKey: key("folder", id)) else { throw Problem.folderMissing }
        var isStale = false
        #if os(macOS)
        let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &isStale)
        #else
        let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale)
        #endif
        guard let url else { throw Problem.folderMissing }
        return url
    }

    private nonisolated static func inside(_ folder: URL, _ work: () throws -> Void) throws {
        guard folder.startAccessingSecurityScopedResource() else { throw Problem.folderMissing }
        defer { folder.stopAccessingSecurityScopedResource() }
        try work()
    }

    /// Waits its turn, so iCloud never uploads or downloads a half-written file.
    private nonisolated static func coordinate(_ url: URL, writing: Bool, _ work: (URL) throws -> Void) throws {
        var failure: NSError?
        var thrown: (any Error)?
        func run(_ url: URL) { do { try work(url) } catch { thrown = error } }
        if writing { NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &failure, byAccessor: run) }
        else { NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &failure, byAccessor: run) }
        if let error = failure ?? thrown { throw error }
    }
}

extension AppDataStore {
    var hasSomethingToBackUp: Bool {
        !(transactions.isEmpty && monthlyBills.isEmpty && incomeSources.isEmpty && cards.isEmpty && savingsGoals.isEmpty && debts.isEmpty && friends.isEmpty && growth.isEmpty)
    }
}

struct CloudBackupView: View {
    @EnvironmentObject private var store: AppDataStore
    @State private var password = ""
    @State private var confirm = ""
    @State private var isChoosing = false
    @State private var isBusy = false
    @State private var message: String?
    @State private var locked: Data?
    @State private var restorePassword = ""
    @State private var refresh = 0

    var body: some View {
        let id = store.activeProfileId
        let isOn = id.map(CloudBackup.isOn) ?? false
        Form {
            if isOn, let id {
                Section {
                    LabeledContent(store.l("Last backup"), value: CloudBackup.lastSaved(id)?.formatted(date: .abbreviated, time: .shortened) ?? store.l("Not yet"))
                    Button { save() } label: { Label(store.l("Back up now"), systemImage: "icloud.and.arrow.up.fill") }.disabled(isBusy)
                    Button { restore() } label: { Label(store.l("Restore the last backup"), systemImage: "icloud.and.arrow.down.fill") }.disabled(isBusy)
                    Button(store.l("Turn off"), role: .destructive) { CloudBackup.turnOff(id); refresh += 1 }
                } footer: {
                    Text(store.l("BUDget saves a new copy when you leave the app, about once an hour. An empty budget never replaces a good backup. Turning this off keeps the file that's already there."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            } else {
                Section {
                    SecureField(store.l("Backup password (8+ characters)"), text: $password).textContentType(.newPassword)
                    SecureField(store.l("Type it again"), text: $confirm).textContentType(.newPassword)
                    Button { isChoosing = true } label: { Label(store.l("Choose a folder"), systemImage: "icloud.fill") }
                        .disabled(password.count < 8 || password != confirm)
                } header: {
                    Text(store.l("Save to iCloud"))
                } footer: {
                    Text(store.l("Pick a folder in iCloud Drive. Your budget is locked with this password before it leaves your iPhone, so nobody else can read it, including BUDget. If you forget the password, the backup can't be opened, so keep it somewhere safe."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            if let message { Text(message).font(.subheadline).listRowBackground(H2Theme.obsidianSurface) }
            Text(store.l("Receipt photos and the Card & ID Vault aren't included. They stay on this iPhone.")).font(.caption).foregroundStyle(.secondary).listRowBackground(Color.clear)
        }
        .id(refresh)
        .h2HideScrollBackground()
        .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
        .navigationTitle(store.l("iCloud Backup"))
        .h2InlineNavigationTitle()
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            guard let id, case .success(let folder) = result else { return }
            do {
                try CloudBackup.turnOn(folder: folder, password: password, for: id)
                (password, confirm) = ("", "")
                refresh += 1
                save()
            } catch { message = store.l(error.localizedDescription) }
        }
        .alert(store.l("Restore this backup?"), isPresented: Binding(get: { locked != nil }, set: { if !$0 { locked = nil } })) {
            SecureField(store.l("Backup password"), text: $restorePassword)
            Button(store.l("Cancel"), role: .cancel) { restorePassword = "" }
            Button(store.l("Replace & Restore"), role: .destructive) {
                guard let data = locked else { return }
                switch store.importBackupFile(data, password: restorePassword) {
                case .success: message = store.l("Your budget is back.")
                case .failure(let error): message = store.l(error.localizedDescription)
                }
                restorePassword = ""
            }
        } message: {
            Text(store.l("It replaces what's in this account now."))
        }
    }

    private func save() {
        run { try await CloudBackup.save(store); message = store.l("Backed up.") }
    }

    private func restore() {
        run { locked = try await CloudBackup.read(store) }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        isBusy = true
        message = nil
        Task {
            do { try await work() } catch { message = store.l(error.localizedDescription) }
            isBusy = false
        }
    }
}
