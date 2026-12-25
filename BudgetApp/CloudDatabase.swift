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
        // Nothing is kept on the device yet, so a stopped upload can't carry on later by itself.
        settings.cacheSettings = MemoryCacheSettings()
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
            result.recordIDs[kind] = Set(records.documents.map(\.documentID))
        }
        return result
    }

    /// The security rules refuse a `createdAt` that differs from the saved one, so if a document
    /// appeared since the preview, the whole batch is rejected and nothing is overwritten.
    func add(_ batch: [CloudWrite]) async throws(CloudUploadProblem) {
        let root = database.collection("users").document(userID)
        let write = database.batch()
        for item in batch {
            var data = item.record.fields.mapValues(\.firestoreValue)
            data["schemaVersion"] = 1
            data["createdAt"] = FieldValue.serverTimestamp()
            data["updatedAt"] = FieldValue.serverTimestamp()
            if let kind = item.kind {
                data["deletedAt"] = NSNull()
                write.setData(data, forDocument: root.collection(kind.rawValue).document(item.record.id))
            } else {
                write.setData(data, forDocument: root)
            }
        }
        let _: Bool = try await answer { done in write.commit { done(true, $0) } }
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
        if case .failure(.offline) = result { try? await database.terminate() }
        return try result.get()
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

private extension CloudValue {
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
