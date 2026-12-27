// Firebase doesn't offer Firestore for Apple Vision Pro in its standard package.
#if canImport(FirebaseFirestore)
import FirebaseCore
import FirebaseFirestore
import Foundation

/// Reads and adds BUDget Cloud documents for one signed-in profile.
@MainActor
final class CloudDatabase: CloudUploadTarget {
    private let app: FirebaseApp
    private let userID: String
    /// Firestore crashes if its settings change after first use, so this remembers which connections are ready.
    private static let configured = NSHashTable<Firestore>.weakObjects()

    /// Returns `nil` when this build isn't set up for the cloud. The profile must be signed in with `CloudAccount`.
    init?(profileID: UUID, userID: String) {
        guard let app = CloudConfiguration.app(for: profileID) else { return nil }
        self.app = app
        self.userID = userID
    }

    private var database: Firestore {
        let database = Firestore.firestore(app: app)
        if Self.configured.contains(database) { return database }
        let settings = FirestoreSettings()
        // Keeps a copy on the phone, so edits made offline are sent later, even if the app was closed.
        settings.cacheSettings = PersistentCacheSettings()
        if CloudConfiguration.usesLocalTestServer {
            settings.host = "127.0.0.1:8080"
            settings.isSSLEnabled = false
        }
        database.settings = settings
        Self.configured.add(database)
        return database
    }

    func contents() async throws(CloudUploadProblem) -> CloudContents {
        let root = database.collection("users").document(userID)
        var result = CloudContents()
        // Always asks the server. A saved copy could be out of date.
        let profile: DocumentSnapshot = try await answer { root.getDocument(source: .server, completion: $0) }
        result.currency = profile.data()?["currency"] as? String
        for kind in CloudKind.allCases {
            let records: QuerySnapshot = try await answer {
                root.collection(kind.rawValue).getDocuments(source: .server, completion: $0)
            }
            result.records[kind] = Dictionary(uniqueKeysWithValues: records.documents.map { ($0.documentID, CloudDocument($0.data())) })
        }
        return result
    }

    /// The security rules refuse a `createdAt` that differs from the saved one, so if a document
    /// appeared since the preview, the whole batch is rejected and nothing is overwritten.
    func add(_ batch: [CloudWrite]) async throws(CloudUploadProblem) {
        let root = database.collection("users").document(userID)
        let write = database.batch()
        for item in batch {
            var data = Self.newDocument(item.record.fields)
            if let kind = item.kind {
                write.setData(data, forDocument: root.collection(kind.rawValue).document(item.record.id))
            } else {
                data["deletedAt"] = nil
                write.setData(data, forDocument: root)
            }
        }
        let _: Bool = try await answer { done in write.commit { done(true, $0) } }
    }

    /// Deletes every record, including soft-deleted ones, then the account's root document.
    /// Records this app doesn't sync yet. Deleting an account must still erase them.
    private static let webOnly = ["jobs", "payEntries", "taxCosts", "freeTrials", "receipts", "fillUps", "carServices", "hangouts"]

    /// Matches `deleteEverything` in the web app. Stop syncing first, so nothing new is written meanwhile.
    func deleteEverything() async throws(CloudUploadProblem) {
        let root = database.collection("users").document(userID)
        // Changes still waiting on this phone go first, so none can reappear after the deletion.
        let _: Bool = try await answer { done in self.database.waitForPendingWrites { done(true, $0) } }
        // Each pass reads from the server. The root is deleted only after a pass finds nothing left.
        for _ in 0..<5 {
            var found = 0
            for name in CloudKind.allCases.map(\.rawValue) + Self.webOnly {
                let records: QuerySnapshot = try await answer {
                    root.collection(name).getDocuments(source: .server, completion: $0)
                }
                let references = records.documents.map(\.reference)
                found += references.count
                // Firestore allows 500 writes in a batch.
                for start in stride(from: 0, to: references.count, by: 400) {
                    let batch = database.batch()
                    references[start..<min(start + 400, references.count)].forEach { batch.deleteDocument($0) }
                    let _: Bool = try await answer { done in batch.commit { done(true, $0) } }
                }
            }
            if found == 0 {
                let _: Bool = try await answer { done in root.delete { done(true, $0) } }
                return
            }
        }
        throw .failed
    }

    /// Firestore waits for a connection for as long as it takes, so this gives up after a while
    /// and drops anything still waiting to be sent.
    private func answer<Value>(
        within limit: Duration = .seconds(30), _ start: (@escaping @Sendable (Value?, (any Error)?) -> Void) -> Void
    ) async throws(CloudUploadProblem) -> Value {
        let reply = Reply<Value>()
        start { value, error in
            MainActor.assumeIsolated {
                if let value, error == nil { reply.finish(.success(value)) } else { reply.finish(.failure(Self.problem(error))) }
            }
        }
        let timer = Task {
            try await Task.sleep(for: limit)
            reply.finish(.failure(.offline))
        }
        defer { timer.cancel() }
        let result = await reply.result()
        if case .failure(.offline) = result { await Self.eraseCache(app) }
        return try result.get()
    }

    private static func newDocument(_ fields: [String: CloudValue]) -> [String: Any] {
        var data = fields.mapValues(\.firestoreValue)
        data["schemaVersion"] = 1
        data["createdAt"] = FieldValue.serverTimestamp()
        data["updatedAt"] = FieldValue.serverTimestamp()
        data["deletedAt"] = NSNull()
        return data
    }

    // MARK: - Live sync

    struct Update {
        /// `nil` if the account has no profile.
        var profile: CloudDocument?
        var records: CloudSync.Records
        var hasWaitingChanges: Bool
        var isFromServer: Bool
    }

    /// Reports everything in the account now and after every change, once each part has loaded.
    /// Changes made here are included straight away, before the server has them.
    func listen(_ report: @escaping (Update) -> Void, onError: @escaping () -> Void) -> () -> Void {
        let root = database.collection("users").document(userID)
        var update = Update(profile: nil, records: [:], hasWaitingChanges: false, isFromServer: false)
        var parts: [String: SnapshotMetadata] = [:]
        func loaded(_ part: String, _ metadata: SnapshotMetadata) {
            parts[part] = metadata
            guard parts.count == CloudKind.allCases.count + 1 else { return }
            update.hasWaitingChanges = parts.values.contains(where: \.hasPendingWrites)
            update.isFromServer = !parts.values.contains(where: \.isFromCache)
            report(update)
        }

        var listeners = [root.addSnapshotListener(includeMetadataChanges: true) { snapshot, _ in
            MainActor.assumeIsolated {
                guard let snapshot else { return onError() }
                update.profile = snapshot.data(with: .estimate).map { CloudDocument($0) }
                loaded("profile", snapshot.metadata)
            }
        }]
        listeners += CloudKind.allCases.map { kind in
            root.collection(kind.rawValue).addSnapshotListener(includeMetadataChanges: true) { snapshot, _ in
                MainActor.assumeIsolated {
                    guard let snapshot else { return onError() }
                    // Estimates matter: a record deleted offline would otherwise look like it still exists.
                    update.records[kind] = Dictionary(uniqueKeysWithValues: snapshot.documents.map {
                        ($0.documentID, CloudDocument($0.data(with: .estimate)))
                    })
                    loaded(kind.rawValue, snapshot.metadata)
                }
            }
        }
        return { listeners.forEach { $0.remove() } }
    }

    /// Saved on the phone at once, then sent when there's a connection.
    func send(_ change: CloudSync.Change, onRefused: @escaping () -> Void) {
        let root = database.collection("users").document(userID)
        func document(_ kind: CloudKind, _ id: String) -> DocumentReference { root.collection(kind.rawValue).document(id) }
        func edited(_ fields: [String: CloudValue]) -> [String: Any] {
            fields.mapValues(\.firestoreValue).merging(["updatedAt": FieldValue.serverTimestamp()]) { $1 }
        }
        let done: @Sendable ((any Error)?) -> Void = { error in
            MainActor.assumeIsolated { if error != nil { onRefused() } }
        }
        switch change {
        case .create(let kind, let id, let fields):
            document(kind, id).setData(Self.newDocument(fields), completion: done)
        case .update(let kind, let id, let fields):
            document(kind, id).updateData(edited(fields), completion: done)
        case .delete(let kind, let id):
            document(kind, id).updateData(["deletedAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()], completion: done)
        case .restore(let kind, let id, let fields):
            document(kind, id).updateData(edited(fields).merging(["deletedAt": NSNull()]) { $1 }, completion: done)
        case .profile(let fields):
            root.updateData(edited(fields), completion: done)
        }
    }

    /// Removes this phone's copy of the cloud data, and anything still waiting to be sent.
    static func eraseCache(profileID: UUID) async {
        guard let app = CloudConfiguration.app(for: profileID) else { return }
        await eraseCache(app)
    }

    private static func eraseCache(_ app: FirebaseApp) async {
        let database = Firestore.firestore(app: app)
        try? await database.terminate()
        try? await database.clearPersistence()
    }

    private static func problem(_ error: (any Error)?) -> CloudUploadProblem {
        guard let error = error as NSError?, error.domain == FirestoreErrorDomain else { return .failed }
        switch FirestoreErrorCode.Code(rawValue: error.code) {
        case .unavailable, .deadlineExceeded: return .offline
        case .permissionDenied, .invalidArgument, .failedPrecondition: return .rejected
        default: return .failed
        }
    }
}

/// Keeps the first of two possible answers: the server's, or the time limit.
@MainActor
private final class Reply<Value> {
    private var value: Result<Value, CloudUploadProblem>?
    private var waiting: CheckedContinuation<Void, Never>?

    func finish(_ result: Result<Value, CloudUploadProblem>) {
        guard value == nil else { return }
        value = result
        waiting?.resume()
        waiting = nil
    }

    func result() async -> Result<Value, CloudUploadProblem> {
        if value == nil { await withCheckedContinuation { waiting = $0 } }
        return value ?? .failure(.failed)
    }
}

private extension CloudDocument {
    init(_ data: [String: Any]) {
        var fields: [String: CloudValue] = [:]
        for (key, value) in data where !["schemaVersion", "createdAt", "updatedAt", "deletedAt"].contains(key) {
            fields[key] = CloudValue(firestore: value)
        }
        self.init(fields: fields, isDeleted: data["deletedAt"] is Timestamp, schemaVersion: data["schemaVersion"] as? Int ?? 1)
    }
}

private extension CloudValue {
    init?(firestore value: Any) {
        switch value {
        case is NSNull: self = .null
        case let value as String: self = .string(value)
        case let value as Timestamp: self = .time(value.dateValue())
        case let value as NSNumber:
            // Firestore gives true and 1 as the same type of object.
            self = CFGetTypeID(value) == CFBooleanGetTypeID() ? .bool(value.boolValue) : .int(value.intValue)
        default: return nil
        }
    }

    var firestoreValue: Any {
        switch self {
        case .string(let value): value
        case .int(let value): value
        case .bool(let value): value
        case .timestamp(let value): Timestamp(date: value)
        case .null: NSNull()
        }
    }
}
#endif
