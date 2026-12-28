import Combine
import Foundation

/// What a cloud account already holds.
nonisolated struct CloudContents: Equatable, Sendable {
    /// `nil` until the account has a profile. The upload adds it last, so this also means "not finished".
    var currency: String?
    /// Every record, including deleted ones, so an upload never brings one back.
    var records: [CloudKind: [String: CloudDocument]] = [:]
    var displayName: String?

    var recordCount: Int { records.values.reduce(0) { $0 + $1.count } }
}

/// One document to add.
nonisolated struct CloudWrite: Equatable, Sendable {
    /// `nil` for the profile.
    let kind: CloudKind?
    let record: CloudRecord
}

/// What an upload would do. It only ever adds documents. Nothing already in the cloud is changed.
struct CloudUploadPreview {
    let plan: CloudMigration.Plan
    let contents: CloudContents

    /// Amounts in two currencies can't be mixed in one account.
    var currencyMatches: Bool {
        contents.currency == nil || plan.profile["currency"] == contents.currency.map { .string($0) }
    }

    func toAdd(_ kind: CloudKind) -> [CloudRecord] {
        let existing = contents.records[kind] ?? [:]
        return (plan.records[kind] ?? []).filter { existing[$0.id] == nil }
    }

    var addCount: Int { CloudKind.allCases.reduce(0) { $0 + toAdd($1).count } }
    var alreadyThereCount: Int { plan.recordCount - addCount }
    /// Records in the cloud that didn't come from this profile.
    var otherCloudCount: Int { contents.recordCount - alreadyThereCount }
    var needsProfile: Bool { contents.currency == nil }
    /// Records here that will change or be removed when syncing starts, because the cloud has another version.
    var differenceCount: Int { CloudSync.differences(plan, contents.records) }

    /// Each batch is saved completely or not at all.
    ///
    /// Cards and the profile go last. A card's balance is dated to this preview, so if an upload is
    /// interrupted and finished later, the transactions already sent can't be counted twice.
    var batches: [[CloudWrite]] {
        let size = 200
        let early = CloudKind.allCases.filter { $0 != .cards }.flatMap { kind in
            toAdd(kind).map { CloudWrite(kind: kind, record: $0) }
        }
        var late = toAdd(.cards).map { CloudWrite(kind: .cards, record: $0) }
        if needsProfile { late.append(CloudWrite(kind: nil, record: CloudRecord(id: "", fields: plan.profile))) }
        return [early, late].flatMap { list in
            stride(from: 0, to: list.count, by: size).map { Array(list[$0..<min($0 + size, list.count)]) }
        }
    }
}

enum CloudUploadProblem: Error {
    case offline, rejected, failed

    /// Pass this through `AppDataStore.l(_:)` before showing it.
    var message: String {
        switch self {
        case .offline: "No connection. Check your internet and try again."
        case .rejected: "The cloud didn't accept this. Check again to see what's there now."
        case .failed: "Something went wrong. Try again."
        }
    }
}

protocol CloudUploadTarget {
    func contents() async throws(CloudUploadProblem) -> CloudContents
    func add(_ batch: [CloudWrite]) async throws(CloudUploadProblem)
}

/// Runs the first upload: look at the cloud, show a preview, then add what's missing.
@MainActor
final class CloudUploader: ObservableObject {
    enum Phase {
        case idle, checking
        case ready(CloudUploadPreview)
        case uploading(done: Int, total: Int)
        case finished(added: Int)
        case stopped(CloudUploadProblem)
    }

    @Published private(set) var phase: Phase = .idle
    private let target: any CloudUploadTarget

    init(target: any CloudUploadTarget) { self.target = target }

    var isBusy: Bool {
        switch phase {
        case .checking, .uploading: true
        default: false
        }
    }

    func check(_ plan: CloudMigration.Plan) async {
        guard !isBusy else { return }
        phase = .checking
        do throws(CloudUploadProblem) {
            phase = .ready(CloudUploadPreview(plan: plan, contents: try await target.contents()))
        } catch {
            phase = .stopped(error)
        }
    }

    /// Uploads exactly what the preview showed. Safe to repeat after a failure.
    func upload(_ preview: CloudUploadPreview) async {
        guard !isBusy, preview.currencyMatches else { return }
        let batches = preview.batches
        phase = .uploading(done: 0, total: preview.addCount)
        var done = 0
        do throws(CloudUploadProblem) {
            for batch in batches {
                try await target.add(batch)
                done += batch.count { $0.kind != nil }
                phase = .uploading(done: done, total: preview.addCount)
            }
            phase = .finished(added: done)
        } catch {
            phase = .stopped(error)
        }
    }
}
