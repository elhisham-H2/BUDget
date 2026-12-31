import Foundation
#if canImport(CoreSpotlight) && os(iOS)
@preconcurrency import CoreSpotlight
import UniformTypeIdentifiers
#endif

// MARK: - CoreSpotlight Non-Sensitive Indexer

nonisolated struct SpotlightItemSpec: Equatable, Hashable, Sendable {
    var uniqueIdentifier: String
    var domainIdentifier: String
    var title: String
    var subtitle: String
    var keywords: [String]
}

enum SpotlightIndexer {
    nonisolated static let domainBill = "ca.sheridancollege.BudgetApp.bill"
    nonisolated static let domainSubscription = "ca.sheridancollege.BudgetApp.subscription"
    nonisolated static let domainNote = "ca.sheridancollege.BudgetApp.note"
    nonisolated static let domainPlace = "ca.sheridancollege.BudgetApp.place"
    nonisolated static let domainTask = "ca.sheridancollege.BudgetApp.task"

    /// Builds strictly non-sensitive Spotlight specs (titles/labels only — never amounts, balances, PINs, or locked notes).
    nonisolated static func buildNonSensitiveItems(
        billTitles: [String],
        subscriptionNames: [String],
        unlockedNotes: [(id: UUID, title: String)],
        placeNames: [String],
        taskTitles: [String]
    ) -> [SpotlightItemSpec] {
        var specs: [SpotlightItemSpec] = []

        for (index, rawTitle) in billTitles.enumerated() {
            let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            specs.append(SpotlightItemSpec(
                uniqueIdentifier: "budgetapp://tab/budgets#bill-\(index)",
                domainIdentifier: domainBill,
                title: title,
                subtitle: "BUDget Monthly Bill",
                keywords: [title, "bill", "budget"]
            ))
        }

        for (index, rawName) in subscriptionNames.enumerated() {
            let title = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            specs.append(SpotlightItemSpec(
                uniqueIdentifier: "budgetapp://tool/subscriptions#sub-\(index)",
                domainIdentifier: domainSubscription,
                title: title,
                subtitle: "BUDget Subscription Radar",
                keywords: [title, "subscription", "recurring"]
            ))
        }

        for note in unlockedNotes {
            let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            specs.append(SpotlightItemSpec(
                uniqueIdentifier: "budgetapp://tool/notes#\(note.id.uuidString)",
                domainIdentifier: domainNote,
                title: title,
                subtitle: "BUDget Note",
                keywords: [title, "note", "notes"]
            ))
        }

        var seenPlaces = Set<String>()
        for rawPlace in placeNames {
            let title = rawPlace.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, seenPlaces.insert(title.lowercased()).inserted else { continue }
            specs.append(SpotlightItemSpec(
                uniqueIdentifier: "budgetapp://tool/places#\(seenPlaces.count)",
                domainIdentifier: domainPlace,
                title: title,
                subtitle: "BUDget Visited Place",
                keywords: [title, "place", "map"]
            ))
        }

        for (index, rawTask) in taskTitles.enumerated() {
            let title = rawTask.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            specs.append(SpotlightItemSpec(
                uniqueIdentifier: "budgetapp://tool/calendar#task-\(index)",
                domainIdentifier: domainTask,
                title: title,
                subtitle: "BUDget Planner Task",
                keywords: [title, "planner", "reminder", "task"]
            ))
        }

        return Array(specs.prefix(120))
    }

    nonisolated static func resolvedURL(from uniqueIdentifier: String?) -> URL? {
        guard let uniqueIdentifier, !uniqueIdentifier.isEmpty else { return nil }
        let base = uniqueIdentifier.split(separator: "#", maxSplits: 1).first.map(String.init) ?? uniqueIdentifier
        return URL(string: base)
    }

    @MainActor
    static func reindex(
        store: AppDataStore,
        notes: [NoteEntry]? = nil,
        tasks: [PlannerEntry]? = nil
    ) {
        let resolvedNotes = notes ?? NotesStudioStore.shared.notes
        let resolvedTasks = tasks ?? PlannerStore.shared.entries
        #if canImport(CoreSpotlight) && os(iOS)
        guard store.isSignedIn, !store.showsKidsView else {
            clearAllIndex()
            return
        }

        let billTitles = store.monthlyBills.prefix(25).map(\.name)
        let subscriptions = SubscriptionRadarService.detect(transactions: store.transactions, bills: store.monthlyBills)
        let subscriptionNames = subscriptions.prefix(25).map(\.displayName)
        let unlockedNotes = resolvedNotes.filter { !$0.isLocked && !$0.isDeleted && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(30)
            .map { (id: $0.id, title: $0.title) }
        let placeNames = VisitedPlace.from(store.transactions).prefix(20).map(\.name)
        let taskTitles = resolvedTasks.filter { !$0.isCompleted }.prefix(25).map(\.title)

        let specs = buildNonSensitiveItems(
            billTitles: billTitles,
            subscriptionNames: subscriptionNames,
            unlockedNotes: Array(unlockedNotes),
            placeNames: placeNames,
            taskTitles: taskTitles
        )

        let items: [CSSearchableItem] = specs.map { spec in
            let attrs = CSSearchableItemAttributeSet(contentType: UTType.text)
            attrs.title = spec.title
            attrs.contentDescription = spec.subtitle
            attrs.keywords = spec.keywords
            let item = CSSearchableItem(
                uniqueIdentifier: spec.uniqueIdentifier,
                domainIdentifier: spec.domainIdentifier,
                attributeSet: attrs
            )
            item.expirationDate = Date().addingTimeInterval(30 * 86_400)
            return item
        }

        Task { @MainActor in
            let index = CSSearchableIndex.default()
            try? await index.deleteAllSearchableItems()
            guard !items.isEmpty else { return }
            try? await index.indexSearchableItems(items)
        }
        #endif
    }

    nonisolated static func clearAllIndex() {
        #if canImport(CoreSpotlight) && os(iOS)
        CSSearchableIndex.default().deleteAllSearchableItems(completionHandler: nil)
        #endif
    }
}
