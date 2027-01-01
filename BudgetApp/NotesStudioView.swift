import SwiftUI
import Combine
import CryptoKit
import WidgetKit

// MARK: - Notes Models & Helpers (Shared bridge lives in BudgetSharedBridge.swift)

nonisolated enum NoteFolder: String, Codable, CaseIterable, Identifiable, Sendable {
    case personal = "Personal"
    case financeTaxes = "Finance & Taxes"
    case ideas = "Ideas"
    case work = "Work"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .personal: return "person.crop.circle.fill"
        case .financeTaxes: return "dollarsign.square.fill"
        case .ideas: return "lightbulb.fill"
        case .work: return "briefcase.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .personal: return "A855F7"
        case .financeTaxes: return "10B981"
        case .ideas: return "F59E0B"
        case .work: return "3B82F6"
        }
    }
}

nonisolated struct NoteChecklistLine: Identifiable, Equatable, Sendable {
    var id: Int { lineIndex }
    var lineIndex: Int
    var isChecked: Bool
    var text: String
}

nonisolated struct NoteEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var body: String = ""
    var folder: NoteFolder = .personal
    var isPinned: Bool = false
    var isLocked: Bool = false
    var encryptedCipherBase64: String? = nil
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date? = nil

    var isDeleted: Bool { deletedAt != nil }

    var wordCount: Int {
        guard !isLocked || encryptedCipherBase64 == nil else { return 0 }
        return body.split { $0.isWhitespace || $0.isNewline }.count
    }

    var readingMinutes: Int {
        max(1, Int(ceil(Double(wordCount) / 200.0)))
    }

    var extractedTags: [String] {
        guard !isLocked || encryptedCipherBase64 == nil else { return [] }
        let words = body.split { $0.isWhitespace || $0.isNewline }
        var seen: Set<String> = []
        var result: [String] = []
        for w in words where w.hasPrefix("#") && w.count > 1 {
            let clean = String(w.dropFirst()).trimmingCharacters(in: CharacterSet.punctuationCharacters)
            if !clean.isEmpty, seen.insert(clean.lowercased()).inserted {
                result.append(clean)
            }
        }
        return result
    }

    var checklistItems: [NoteChecklistLine] {
        guard !isLocked || encryptedCipherBase64 == nil else { return [] }
        let lines = body.components(separatedBy: "\n")
        var items: [NoteChecklistLine] = []
        for (idx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("[ ] ") {
                let text = trimmed.replacingOccurrences(of: "- [ ] ", with: "").replacingOccurrences(of: "[ ] ", with: "")
                items.append(NoteChecklistLine(lineIndex: idx, isChecked: false, text: text))
            } else if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") || trimmed.hasPrefix("[x] ") {
                let text = trimmed
                    .replacingOccurrences(of: "- [x] ", with: "")
                    .replacingOccurrences(of: "- [X] ", with: "")
                    .replacingOccurrences(of: "[x] ", with: "")
                items.append(NoteChecklistLine(lineIndex: idx, isChecked: true, text: text))
            }
        }
        return items
    }

    var hasChecklist: Bool { !checklistItems.isEmpty }

    var checklistCompletion: Double {
        let items = checklistItems
        guard !items.isEmpty else { return 0 }
        let done = items.filter(\.isChecked).count
        return Double(done) / Double(items.count)
    }

    mutating func toggleChecklistLine(at lineIndex: Int) {
        var lines = body.components(separatedBy: "\n")
        guard lines.indices.contains(lineIndex) else { return }
        let line = lines[lineIndex]
        if line.contains("[ ]") {
            lines[lineIndex] = line.replacingOccurrences(of: "[ ]", with: "[x]")
        } else if line.contains("[x]") || line.contains("[X]") {
            lines[lineIndex] = line.replacingOccurrences(of: "[x]", with: "[ ]").replacingOccurrences(of: "[X]", with: "[ ]")
        }
        body = lines.joined(separator: "\n")
        updatedAt = Date()
    }

    func toMarkdownDocument() -> String {
        let header = "# \(title.isEmpty ? "Untitled Note" : title)\n\n"
        return header + body
    }

    /// Evaluates inline math lines beginning with `= ` (e.g. `= 420 * 1.13`).
    static func evaluateInlineExpressions(in text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        let updated = lines.map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("="), !trimmed.contains("→") else { return line }
            let expr = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
            guard !expr.isEmpty, let result = CalculatorEngine.evaluate(expr) else { return line }
            return "\(line) → \(CalculatorEngine.formatDisplay(result))"
        }
        return updated.joined(separator: "\n")
    }
}

// MARK: - Notes Store with Per-Note AES-GCM Lock

@MainActor
final class NotesStudioStore: ObservableObject {
    static let shared = NotesStudioStore()

    private let storageKey = "h2_notes_studio_v1"
    private let lockKeyAccount = "h2-notes-aes-master-key-v1"

    @Published var notes: [NoteEntry] = [] {
        didSet { save(); syncBridge() }
    }

    private init() {
        load()
        syncBridge()
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([NoteEntry].self, from: data) {
            notes = decoded
            return
        }
        notes = [
            NoteEntry(
                title: "Tax & Deduction Checklist",
                body: "# 2026 Receipts & Taxes\n- [ ] Export FHSA / RRSP slip #taxes\n- [ ] Back up Business receipts #finance\n- [x] Verify Vault recovery codes\n\n= 1250 + 420",
                folder: .financeTaxes,
                isPinned: true
            ),
            NoteEntry(
                title: "Quick Brainstorm",
                body: "Capture ideas fast with #hashtags, inline math (`= 48 * 12`), Markdown formatting, and Face ID + Vault PIN note locking.",
                folder: .ideas
            )
        ]
    }

    private func save() {
        if let data = try? JSONEncoder().encode(notes) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func upsert(_ note: NoteEntry) {
        var copy = note
        copy.updatedAt = Date()
        if let idx = notes.firstIndex(where: { $0.id == copy.id }) {
            notes[idx] = copy
        } else {
            notes.insert(copy, at: 0)
        }
    }

    func lockNote(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        let plainText = notes[idx].body
        do {
            let key = try loadOrCreateNoteKey()
            let sealed = try AES.GCM.seal(Data(plainText.utf8), using: key)
            guard let combined = sealed.combined else { return }
            notes[idx].encryptedCipherBase64 = combined.base64EncodedString()
            notes[idx].body = ""
            notes[idx].isLocked = true
        } catch {
            return
        }
    }

    func decryptedBody(for note: NoteEntry) -> String? {
        guard note.isLocked else { return note.body }
        guard let b64 = note.encryptedCipherBase64, let data = Data(base64Encoded: b64) else {
            return note.body
        }
        do {
            let key = try loadOrCreateNoteKey()
            let box = try AES.GCM.SealedBox(combined: data)
            let plain = try AES.GCM.open(box, using: key)
            return String(data: plain, encoding: .utf8)
        } catch {
            return nil
        }
    }

    func saveDecryptedBody(_ newBody: String, for lockedNoteId: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == lockedNoteId }) else { return }
        if notes[idx].isLocked {
            do {
                let key = try loadOrCreateNoteKey()
                if let combined = try AES.GCM.seal(Data(newBody.utf8), using: key).combined {
                    notes[idx].encryptedCipherBase64 = combined.base64EncodedString()
                    notes[idx].body = ""
                    notes[idx].updatedAt = Date()
                }
            } catch {
                return
            }
        } else {
            notes[idx].body = newBody
            notes[idx].updatedAt = Date()
        }
    }

    func unlockNotePermanently(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }),
              let plain = decryptedBody(for: notes[idx]) else { return }
        notes[idx].body = plain
        notes[idx].encryptedCipherBase64 = nil
        notes[idx].isLocked = false
        notes[idx].updatedAt = Date()
    }

    func toggleChecklistLine(noteId: UUID, lineIndex: Int) {
        guard let idx = notes.firstIndex(where: { $0.id == noteId }), !notes[idx].isLocked else { return }
        notes[idx].toggleChecklistLine(at: lineIndex)
    }

    func togglePin(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].isPinned.toggle()
    }

    func moveToTrash(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        if notes[idx].isDeleted {
            notes.remove(at: idx)
        } else {
            notes[idx].deletedAt = Date()
            notes[idx].isPinned = false
        }
    }

    func restore(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].deletedAt = nil
    }

    private func loadOrCreateNoteKey() throws -> SymmetricKey {
        if let existing = PrivateKeychain.read(lockKeyAccount), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let fresh = SymmetricKey(size: .bits256)
        let raw = fresh.withUnsafeBytes { Data($0) }
        PrivateKeychain.write(raw, lockKeyAccount)
        return fresh
    }

    private func syncBridge() {
        let active = notes.filter { !$0.isDeleted }
        let unlockedSorted = active
            .filter { !$0.isLocked }
            .sorted { ($0.isPinned ? 0 : 1, $0.updatedAt) < ($1.isPinned ? 0 : 1, $1.updatedAt) }
        let pinned = active.first(where: \.isPinned) ?? unlockedSorted.first
        let preview = pinned.flatMap { n -> String? in
            n.isLocked ? "Locked Note" : String(n.body.prefix(90))
        }
        NotesSharedBridge.save(WidgetNoteSummaryPayload(
            totalCount: active.count,
            pinnedTitle: pinned?.title,
            pinnedPreview: preview,
            updatedAt: Date()
        ))
        NotificationCenter.default.post(name: .h2SharedTelemetryChanged, object: nil)
        #if canImport(WidgetKit) && !os(tvOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

// MARK: - Notes Studio View

struct NotesStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var notesStore = NotesStudioStore.shared

    enum NoteScope: String, CaseIterable, Identifiable {
        case all = "All Notes"
        case pinned = "Pinned"
        case checklists = "Checklists"
        case locked = "Locked"
        case trash = "Trash"
        var id: String { rawValue }
    }

    @State private var scope: NoteScope = .all
    @State private var selectedFolder: NoteFolder? = nil
    @State private var selectedTag: String? = nil
    @State private var searchText = ""
    @State private var editingNote: NoteEntry?
    @State private var editingInitialBody: String = ""
    @State private var pendingLockedNoteForPIN: NoteEntry?
    @State private var gateError: String?

    private var allTags: [String] {
        var set: Set<String> = []
        var list: [String] = []
        for note in notesStore.notes where !note.isDeleted {
            for t in note.extractedTags where set.insert(t.lowercased()).inserted {
                list.append(t)
            }
        }
        return list.sorted()
    }

    private var filteredNotes: [NoteEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return notesStore.notes.filter { note in
            switch scope {
            case .all:
                if note.isDeleted { return false }
                if let folder = selectedFolder, note.folder != folder { return false }
            case .pinned:
                guard !note.isDeleted, note.isPinned else { return false }
            case .checklists:
                guard !note.isDeleted, note.hasChecklist else { return false }
            case .locked:
                guard !note.isDeleted, note.isLocked else { return false }
            case .trash:
                guard note.isDeleted else { return false }
            }

            if let selectedTag {
                guard note.extractedTags.contains(where: { $0.caseInsensitiveCompare(selectedTag) == .orderedSame }) else {
                    return false
                }
            }

            guard !query.isEmpty else { return true }
            return note.title.localizedCaseInsensitiveContains(query)
                || (!note.isLocked && note.body.localizedCaseInsensitiveContains(query))
        }
        .sorted { ($0.isPinned ? 0 : 1, $1.updatedAt) < ($1.isPinned ? 0 : 1, $0.updatedAt) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        scopeChips
                        folderStrip
                        if !allTags.isEmpty { tagStrip }

                        if filteredNotes.isEmpty {
                            emptyNotesCard
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredNotes) { note in
                                    noteCard(note)
                                }
                            }
                        }
                    }
                    .padding()
                }
                .searchable(text: $searchText, prompt: store.l("Search titles, text, #tags"))
            }
            .navigationTitle(store.l("Notes Studio"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 10) {
                        VoiceMicButton(destination: .note) { spoken in
                            let titleGuess = String(spoken.split(separator: " ").prefix(5).joined(separator: " "))
                            let fresh = NoteEntry(title: titleGuess, body: "", folder: selectedFolder ?? .personal)
                            editingInitialBody = spoken
                            editingNote = fresh
                        }
                        Button {
                            let fresh = NoteEntry(title: "", body: "", folder: selectedFolder ?? .personal)
                            editingInitialBody = ""
                            editingNote = fresh
                        } label: {
                            Image(systemName: "square.and.pencil")
                        }
                        Button(store.l("Done")) { dismiss() }
                    }
                }
            }
            .sheet(item: $editingNote) { note in
                NoteEditorSheet(note: note, initialBody: editingInitialBody)
                    .environmentObject(store)
            }
            .sheet(item: $pendingLockedNoteForPIN) { note in
                VaultPINGateSheet(
                    title: "Unlock Protected Note",
                    subtitle: "Enter your Vault PIN to decrypt and open \"\(note.title.isEmpty ? "Untitled" : note.title)\"."
                ) {
                    if let body = notesStore.decryptedBody(for: note) {
                        editingInitialBody = body
                        editingNote = note
                    }
                }
                .environmentObject(store)
            }
            .alert(store.l("Note Lock"), isPresented: Binding(get: { gateError != nil }, set: { if !$0 { gateError = nil } })) {
                Button(store.l("OK"), role: .cancel) { gateError = nil }
            } message: {
                Text(gateError ?? "")
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private var scopeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NoteScope.allCases) { item in
                    let selected = scope == item
                    Button {
                        scope = item
                        if item != .all { selectedFolder = nil }
                        H2Haptic.tap()
                    } label: {
                        Text(store.l(item.rawValue))
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var folderStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NoteFolder.allCases) { folder in
                    let selected = selectedFolder == folder && scope == .all
                    let tint = Color(hex: folder.colorHex) ?? store.activeAccent.inkHighlight
                    Button {
                        scope = .all
                        selectedFolder = selected ? nil : folder
                    } label: {
                        Label(store.l(folder.rawValue), systemImage: folder.icon)
                            .font(.caption2.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? tint.opacity(0.28) : H2Theme.obsidianSurface, in: Capsule())
                            .overlay(Capsule().stroke(selected ? tint : H2Theme.subtleStroke, lineWidth: 1))
                            .foregroundStyle(selected ? .white : tint)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var tagStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(allTags, id: \.self) { tag in
                    let active = selectedTag?.caseInsensitiveCompare(tag) == .orderedSame
                    Button("#\(tag)") {
                        selectedTag = active ? nil : tag
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(active ? store.activeAccent.inkHighlight.opacity(0.28) : Color.white.opacity(0.06), in: Capsule())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func noteCard(_ note: NoteEntry) -> some View {
        let folderTint = Color(hex: note.folder.colorHex) ?? store.activeAccent.inkHighlight

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                if note.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
                Text(note.title.isEmpty ? store.l("Untitled Note") : note.title)
                    .font(.headline.bold())
                    .lineLimit(1)
                Spacer()
                if note.isLocked {
                    Label(store.l("Locked"), systemImage: "lock.fill")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.2), in: Capsule())
                        .foregroundStyle(.orange)
                } else {
                    Text(note.updatedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if note.isLocked {
                Text(store.l("Encrypted with AES-256-GCM. Tap to unlock with Face ID or Vault PIN."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(note.body.isEmpty ? store.l("Tap to start writing...") : note.body)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)

                if note.hasChecklist {
                    ProgressView(value: note.checklistCompletion)
                        .tint(.green)
                    let doneCount = note.checklistItems.filter(\.isChecked).count
                    Text("\(doneCount)/\(note.checklistItems.count) checklist items completed")
                        .font(.caption2.bold())
                        .foregroundStyle(.green)
                }
            }

            HStack(spacing: 8) {
                Label(note.folder.rawValue, systemImage: note.folder.icon)
                    .font(.caption2.bold())
                    .foregroundStyle(folderTint)
                if !note.isLocked {
                    Text("· \(note.wordCount) words · \(note.readingMinutes)m read")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ForEach(note.extractedTags.prefix(2), id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.caption2.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
        .contentShape(Rectangle())
        .onTapGesture { openNote(note) }
        .contextMenu {
            if note.isDeleted {
                Button { notesStore.restore(id: note.id) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }
                Button(role: .destructive) { notesStore.moveToTrash(id: note.id) } label: { Label("Delete Permanently", systemImage: "trash.slash") }
            } else {
                Button { notesStore.togglePin(id: note.id) } label: { Label(note.isPinned ? "Unpin" : "Pin to Top", systemImage: "pin") }
                if !note.isLocked {
                    Button { notesStore.lockNote(id: note.id) } label: { Label("Lock Note (AES-GCM)", systemImage: "lock.fill") }
                }
                Button(role: .destructive) { notesStore.moveToTrash(id: note.id) } label: { Label("Move to Trash", systemImage: "trash") }
            }
        }
    }

    private var emptyNotesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.l("Notes Studio")).h2Heading()
            Text(store.l("Write Markdown notes, interactive checklists, inline math (`= 24 * 12`), and AES-256-GCM locked notes."))
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                let fresh = NoteEntry(title: "", body: "", folder: selectedFolder ?? .personal)
                editingInitialBody = ""
                editingNote = fresh
            } label: {
                Label(store.l("Create Note"), systemImage: "square.and.pencil")
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func openNote(_ note: NoteEntry) {
        if note.isLocked {
            Task {
                let outcome = await NotificationAndSecurityService.authenticateDetailed(reason: store.l("Unlock protected note"))
                if outcome.succeeded, let plain = notesStore.decryptedBody(for: note) {
                    editingInitialBody = plain
                    editingNote = note
                } else if PINLock.vault.isSet {
                    pendingLockedNoteForPIN = note
                } else {
                    gateError = outcome.failureMessage ?? store.l("Face ID is required to unlock this note.")
                }
            }
        } else {
            editingInitialBody = note.body
            editingNote = note
        }
    }
}

private struct NoteEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @ObservedObject private var notesStore = NotesStudioStore.shared

    @State var note: NoteEntry
    @State var bodyText: String
    @State private var showChecklistInteractive = false
    @State private var showingDocScanner = false
    @State private var isScanningDoc = false

    init(note: NoteEntry, initialBody: String) {
        _note = State(initialValue: note)
        _bodyText = State(initialValue: initialBody)
    }

    private var tempNoteForChecklist: NoteEntry {
        var n = note
        n.isLocked = false
        n.body = bodyText
        return n
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        TextField(store.l("Note Title"), text: $note.title)
                            .font(.title3.bold())
                        Picker("", selection: $note.folder) {
                            ForEach(NoteFolder.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    .padding(.horizontal)

                    // Formatting & Block Toolbar
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            formatBtn("H1") { insertBlock("# ") }
                            formatBtn("H2") { insertBlock("## ") }
                            formatBtn("B") { bodyText += "**bold**" }
                            formatBtn("I") { bodyText += "*italic*" }
                            formatBtn("Code") { bodyText += "\n```\n\n```" }
                            formatBtn("Checklist") { insertBlock("- [ ] ") }
                            formatBtn("Callout") { insertBlock("> 💡 ") }
                            formatBtn("Time") { bodyText += "\n[\(Date().formatted(date: .abbreviated, time: .shortened))] " }
                            formatBtn("Calc =") {
                                bodyText = NoteEntry.evaluateInlineExpressions(in: bodyText)
                                H2Haptic.success()
                            }
                            #if canImport(VisionKit) && os(iOS)
                            if DocumentCameraScannerView.isSupported {
                                formatBtn("Scan PDF") {
                                    showingDocScanner = true
                                }
                            }
                            #endif
                        }
                        .padding(.horizontal)
                    }

                    if showChecklistInteractive && !tempNoteForChecklist.checklistItems.isEmpty {
                        List {
                            ForEach(tempNoteForChecklist.checklistItems) { item in
                                Button {
                                    var updated = tempNoteForChecklist
                                    updated.toggleChecklistLine(at: item.lineIndex)
                                    bodyText = updated.body
                                    H2Haptic.tap()
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(item.isChecked ? .green : store.activeAccent.inkHighlight)
                                        Text(item.text)
                                            .strikethrough(item.isChecked)
                                            .foregroundStyle(item.isChecked ? .secondary : H2Theme.primaryText)
                                    }
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(H2Theme.obsidianSurface)
                            }
                        }
                        .h2HideScrollBackground()
                    } else {
                        TextEditor(text: $bodyText)
                            .scrollContentBackground(.hidden)
                            .font(.body)
                            .padding(10)
                            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 16))
                            .padding(.horizontal)
                    }

                    if isScanningDoc {
                        ProgressView(store.l("Extracting OCR & saving encrypted PDF…"))
                            .font(.caption)
                            .padding(.horizontal)
                    }

                    let wc = bodyText.split { $0.isWhitespace || $0.isNewline }.count
                    HStack {
                        Text("\(wc) words · \(bodyText.count) chars")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !tempNoteForChecklist.checklistItems.isEmpty {
                            Button(showChecklistInteractive ? store.l("Edit Text") : store.l("Interactive Checklist")) {
                                showChecklistInteractive.toggle()
                            }
                            .font(.caption.bold())
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
                .padding(.top, 8)
            }
            .navigationTitle(note.isLocked ? store.l("Locked Note 🔐") : store.l("Edit Note"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Close")) {
                        persistAndClose()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 12) {
                        Button {
                            note.isPinned.toggle()
                        } label: {
                            Image(systemName: note.isPinned ? "pin.fill" : "pin")
                        }
                        Button {
                            if note.isLocked {
                                note.body = bodyText
                                note.encryptedCipherBase64 = nil
                                note.isLocked = false
                            } else {
                                note.body = bodyText
                                note.isLocked = true
                            }
                        } label: {
                            Image(systemName: note.isLocked ? "lock.fill" : "lock.open")
                        }
                        ShareLink(item: "# \(note.title)\n\n\(bodyText)") {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        #if canImport(VisionKit) && os(iOS)
        .fullScreenCover(isPresented: $showingDocScanner) {
            DocumentCameraScannerView(
                onComplete: { pages in
                    showingDocScanner = false
                    guard !pages.isEmpty else { return }
                    Task {
                        isScanningDoc = true
                        let ocr = await DocumentOCRPipeline.recognizeText(fromImagesData: pages)
                        if let pdfData = DocumentOCRPipeline.buildPDF(fromImageDataList: pages) {
                            let docTitle = note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? (ocr.split(separator: "\n").first.map { String($0.prefix(40)) } ?? "Scanned Note PDF")
                                : note.title
                            _ = try? EncryptedDocLocker.shared.saveDocument(
                                title: docTitle,
                                category: .other,
                                pdfData: pdfData,
                                extractedText: ocr,
                                pageCount: pages.count
                            )
                        }
                        if !ocr.isEmpty {
                            if !bodyText.isEmpty && !bodyText.hasSuffix("\n") {
                                bodyText += "\n\n"
                            }
                            bodyText += "Scanned PDF OCR:\n" + ocr
                            H2Haptic.success()
                        }
                        isScanningDoc = false
                    }
                },
                onCancel: { showingDocScanner = false }
            )
            .ignoresSafeArea()
        }
        #endif
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func formatBtn(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            H2Haptic.tap()
            action()
        } label: {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(H2Theme.obsidianElevated, in: Capsule())
                .foregroundStyle(store.activeAccent.inkHighlight)
        }
        .buttonStyle(.plain)
    }

    private func insertBlock(_ prefix: String) {
        if bodyText.isEmpty || bodyText.hasSuffix("\n") {
            bodyText += prefix
        } else {
            bodyText += "\n" + prefix
        }
    }

    private func persistAndClose() {
        let trimmedTitle = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty || !trimmedBody.isEmpty else {
            dismiss()
            return
        }
        let evaluated = NoteEntry.evaluateInlineExpressions(in: bodyText)
        let wasLocked = note.isLocked
        note.body = wasLocked ? "" : evaluated
        note.isLocked = false
        notesStore.upsert(note)
        if wasLocked {
            notesStore.lockNote(id: note.id)
            notesStore.saveDecryptedBody(evaluated, for: note.id)
        }
        dismiss()
    }
}
