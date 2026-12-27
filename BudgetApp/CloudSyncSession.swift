#if canImport(FirebaseFirestore)
import Combine
import Foundation

/// Syncs the signed-in profile with BUDget Cloud while the app is open.
@MainActor
final class CloudSyncSession: ObservableObject {
    enum Status: Equatable {
        case connecting, upToDate
        /// Saved on this phone, but not in the cloud yet.
        case waiting
        case offline
        case confirmDeletions(Int)
        case stopped(Reason)
    }

    enum Reason: Equatable {
        case signedOut, accountMissing, currencyChanged, notPersonal, appTooOld, failed

        /// Pass this through `AppDataStore.l(_:)` before showing it.
        var message: String {
            switch self {
            case .signedOut: "Sign in again to keep syncing."
            case .accountMissing: "This cloud account has no budget anymore. Your budget is safe on this device."
            case .currencyChanged: "Syncing stopped because this profile's currency doesn't match the cloud."
            case .notPersonal: "Syncing is paused. Only personal budgets sync."
            case .appTooOld: "Update BUDget to keep syncing."
            case .failed: "Syncing stopped. Open BUDget again to retry."
            }
        }
    }

    @Published private(set) var status: Status = .connecting
    @Published private(set) var notSent = 0
    @Published private(set) var transfers = 0
    /// Set when the server refuses a change. The cloud's version is then shown on the phone.
    @Published private(set) var wasRefused = false

    let profileID: UUID
    private let database: CloudDatabase
    private unowned let store: AppDataStore
    private var memory: CloudSync.Memory
    private var latest: CloudDatabase.Update?
    private var stopListening: (() -> Void)?
    private var isScheduled = false

    init(profileID: UUID, database: CloudDatabase, store: AppDataStore) {
        self.profileID = profileID
        self.database = database
        self.store = store
        memory = Self.loadMemory(profileID)
        stopListening = database.listen { [weak self] in
            self?.latest = $0
            self?.syncSoon()
        } onError: { [weak self] in
            self?.stop(.failed)
        }
    }

    func stop(_ reason: Reason? = nil) {
        stopListening?()
        stopListening = nil
        if let reason { status = .stopped(reason) }
    }

    /// Several lists often change together, so this waits for the current change to finish.
    func syncSoon() {
        guard !isScheduled else { return }
        isScheduled = true
        Task { [weak self] in
            self?.isScheduled = false
            self?.sync()
        }
    }

    func resolveDeletions(_ choice: CloudSync.LargeDeletion) { sync(largeDeletion: choice) }

    private func sync(largeDeletion: CloudSync.LargeDeletion = .ask) {
        guard stopListening != nil, let latest, store.activeProfileId == profileID,
              let profile = store.activeProfile, let ledger = store.currentBundleSnapshot() else { return }
        guard ledger.workspaceMode == .personal else { status = .stopped(.notPersonal); return }
        guard let cloudProfile = latest.profile else {
            // Only the server can say for certain that the account is empty.
            status = latest.isFromServer ? .stopped(.accountMissing) : .connecting
            return
        }
        guard !cloudProfile.isTooNew else { status = .stopped(.appTooOld); return }
        guard cloudProfile.fields["currency"]?.text == profile.currency.code else { status = .stopped(.currencyChanged); return }

        let outcome = CloudSync.reconcile(
            profile: profile, ledger: ledger, memory: memory,
            snapshot: CloudSync.Snapshot(profile: cloudProfile.fields, records: latest.records),
            editedBalances: store.cloudEditedBalances, largeDeletion: largeDeletion
        )
        if outcome.deletionsToConfirm > 0 {
            status = .confirmDeletions(outcome.deletionsToConfirm)
            return
        }

        // Sent before the memory is saved. If the app closes in between, the same comparison finds the change again.
        for change in outcome.changes {
            database.send(change) { [weak self] in self?.wasRefused = true }
        }
        store.applyCloudChanges(outcome.ledger, cycleStartDay: outcome.cycleStartDay)
        if memory != outcome.memory {
            memory = outcome.memory
            Self.saveMemory(memory, profileID)
        }
        notSent = outcome.notSent
        transfers = outcome.transfers
        let isWaiting = latest.hasWaitingChanges || !outcome.changes.isEmpty
        status = isWaiting ? .waiting : latest.isFromServer ? .upToDate : .offline
    }

    // MARK: - What both sides looked like after the last sync

    private static func memoryURL(_ profileID: UUID) -> URL {
        URL.applicationSupportDirectory.appending(path: "CloudSync/\(profileID.uuidString.lowercased()).json")
    }

    private static func loadMemory(_ profileID: UUID) -> CloudSync.Memory {
        guard let data = try? Data(contentsOf: memoryURL(profileID)) else { return CloudSync.Memory() }
        return (try? JSONDecoder().decode(CloudSync.Memory.self, from: data)) ?? CloudSync.Memory()
    }

    private static func saveMemory(_ memory: CloudSync.Memory, _ profileID: UUID) {
        let url = memoryURL(profileID)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(memory).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func eraseMemory(_ profileID: UUID) { try? FileManager.default.removeItem(at: memoryURL(profileID)) }
}

/// Starts and stops syncing as people switch profiles.
@MainActor
final class CloudSyncController: ObservableObject {
    static let shared = CloudSyncController()

    @Published private(set) var session: CloudSyncSession?
    private weak var store: AppDataStore?
    private var watching: Set<AnyCancellable> = []

    /// Call once, when the app opens.
    func attach(_ store: AppDataStore) {
        guard CloudConfiguration.isAvailable, self.store == nil else { return }
        self.store = store
        store.onLedgerChange = { [weak self] in self?.session?.syncSoon() }
        store.onCloudUnlink = { [weak self] id in self?.disconnect(id) }
        store.$activeProfileId.combineLatest(store.$isSignedIn)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
            .store(in: &watching)
        refresh()
    }

    /// Also call this when the app comes back to the front, because a new budget cycle may have started.
    func refresh() {
        guard let store else { return }
        guard store.isSignedIn, let id = store.activeProfileId, let userID = store.cloudLinks[id],
              !store.cloudDeletionPending.contains(id) else {
            session?.stop()
            session = nil
            return
        }
        if let session, session.profileID == id {
            if case .stopped(let reason) = session.status, reason == .signedOut || reason == .failed {} else {
                session.syncSoon()
                return
            }
        }
        session?.stop()
        session = nil
        guard let database = CloudDatabase(profileID: id, userID: userID) else { return }
        let new = CloudSyncSession(profileID: id, database: database, store: store)
        if CloudAccount(profileID: id)?.userID != userID { new.stop(.signedOut) }
        session = new
    }

    /// Turns on syncing after the first upload.
    func connect(profileID: UUID, userID: String) {
        CloudSyncSession.eraseMemory(profileID)
        store?.cloudLinks[profileID] = userID
        refresh()
    }

    /// Stops syncing while the cloud account is deleted. Keeps the link until the deletion has finished.
    func pause(_ profileID: UUID) {
        guard session?.profileID == profileID else { return }
        session?.stop()
        session = nil
    }

    /// Stops syncing. The budget stays on this phone and in the cloud.
    func disconnect(_ profileID: UUID) {
        if session?.profileID == profileID {
            session?.stop()
            session = nil
        }
        store?.cloudLinks[profileID] = nil
        CloudSyncSession.eraseMemory(profileID)
        Task { await CloudDatabase.eraseCache(profileID: profileID) }
    }
}
#endif
