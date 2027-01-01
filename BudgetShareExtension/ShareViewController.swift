import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - App Group Queue Mirror (matches BudgetSharedBridge)

private enum ShareBridgeConst {
    static let appGroupID = "group.ca.sheridancollege.BudgetApp"
    static let storageKey = "h2_share_extension_queue_v1"
    static let folderName = "SharedImports"
}

private enum ShareKind: String, Codable, Sendable {
    case receiptImage
    case statementFile
    case pdfDocument
    case textNote
    case urlLink
}

private struct ShareQueueItem: Codable, Identifiable, Sendable {
    var id: UUID = UUID()
    var kind: ShareKind
    var title: String
    var text: String? = nil
    var urlString: String? = nil
    var fileName: String? = nil
    var storedRelativePath: String? = nil
    var createdAt: Date = Date()
}

private enum ShareQueueWriter {
    static func importsDirectory() -> URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ShareBridgeConst.appGroupID)
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent(ShareBridgeConst.folderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func enqueue(
        kind: ShareKind,
        title: String,
        text: String? = nil,
        urlString: String? = nil,
        fileName: String? = nil,
        fileData: Data? = nil
    ) {
        let id = UUID()
        var relPath: String? = nil
        if let fileData, !fileData.isEmpty {
            let ext = (fileName as NSString?)?.pathExtension
            let cleanExt = (ext?.isEmpty == false) ? ext! : "dat"
            let key = "\(id.uuidString).\(cleanExt)"
            let dest = importsDirectory().appendingPathComponent(key)
            try? fileData.write(to: dest, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            relPath = key
        }
        let item = ShareQueueItem(
            id: id,
            kind: kind,
            title: title,
            text: text,
            urlString: urlString,
            fileName: fileName,
            storedRelativePath: relPath,
            createdAt: Date()
        )
        let store = UserDefaults(suiteName: ShareBridgeConst.appGroupID) ?? .standard
        var existing: [ShareQueueItem] = []
        if let data = store.data(forKey: ShareBridgeConst.storageKey),
           let decoded = try? JSONDecoder().decode([ShareQueueItem].self, from: data) {
            existing = decoded
        }
        existing.insert(item, at: 0)
        if existing.count > 25 {
            existing = Array(existing.prefix(25))
        }
        if let encoded = try? JSONEncoder().encode(existing) {
            store.set(encoded, forKey: ShareBridgeConst.storageKey)
        }
    }
}

// MARK: - Share View Controller

@MainActor
final class ShareViewController: UIViewController {
    private var hostingController: UIHostingController<ShareSheetRootView>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let root = ShareSheetRootView(
            extensionItems: items,
            onCancel: { [weak self] in
                self?.extensionContext?.cancelRequest(withError: NSError(domain: "ca.sheridancollege.BudgetApp.share", code: 0))
            },
            onSaved: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
            }
        )
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        self.hostingController = host
    }
}

private struct ExtractedShareDraft: Equatable {
    var kind: ShareKind = .textNote
    var title: String = "Shared Item"
    var text: String = ""
    var urlString: String? = nil
    var fileName: String? = nil
    var fileData: Data? = nil
}

private struct ShareSheetRootView: View {
    let extensionItems: [NSExtensionItem]
    var onCancel: () -> Void
    var onSaved: () -> Void

    @State private var draft = ExtractedShareDraft()
    @State private var selectedKind: ShareKind = .receiptImage
    @State private var isLoading = true
    @State private var didSave = false

    var body: some View {
        NavigationStack {
            Form {
                if isLoading {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Preparing shared item for BUDget…")
                            .font(.subheadline)
                    }
                } else if didSave {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.largeTitle)
                            .foregroundStyle(.green)
                        Text("Saved to BUDget Inbox")
                            .font(.headline)
                        Text("Open BUDget to review and import as a Receipt, Bank Statement, Note, or Expense.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                } else {
                    Section("Destination Type") {
                        Picker("Import As", selection: $selectedKind) {
                            Text("Receipt Photo / Document").tag(ShareKind.receiptImage)
                            Text("Bank Statement (CSV / OFX / PDF)").tag(ShareKind.statementFile)
                            Text("Encrypted PDF Document").tag(ShareKind.pdfDocument)
                            Text("Quick Note / Expense Text").tag(ShareKind.textNote)
                            Text("Web Link").tag(ShareKind.urlLink)
                        }
                    }

                    Section("Details") {
                        TextField("Title", text: $draft.title)
                        if let fileName = draft.fileName {
                            LabeledContent("File", value: fileName)
                        }
                        if let urlString = draft.urlString {
                            LabeledContent("URL", value: urlString)
                        }
                        if !draft.text.isEmpty || selectedKind == .textNote {
                            TextEditor(text: $draft.text)
                                .frame(minHeight: 80)
                        }
                    }
                }
            }
            .navigationTitle("Send to BUDget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if !isLoading && !didSave {
                        Button("Save") {
                            saveToAppGroup()
                        }
                        .fontWeight(.bold)
                    }
                }
            }
            .task {
                await extractFirstSupportedAttachment()
            }
        }
    }

    private func saveToAppGroup() {
        ShareQueueWriter.enqueue(
            kind: selectedKind,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Shared Item" : draft.title,
            text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft.text,
            urlString: draft.urlString,
            fileName: draft.fileName,
            fileData: draft.fileData
        )
        didSave = true
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            onSaved()
        }
    }

    private func extractFirstSupportedAttachment() async {
        defer { isLoading = false }
        var found = ExtractedShareDraft()

        for item in extensionItems {
            if let attributed = item.attributedContentText?.string.trimmingCharacters(in: .whitespacesAndNewlines),
               !attributed.isEmpty {
                found.text = attributed
                found.title = String(attributed.prefix(40))
                found.kind = .textNote
            }

            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier),
                   let data = await loadDataRepresentation(provider: provider, typeIdentifier: UTType.pdf.identifier) {
                    let name = (provider.suggestedName ?? "SharedDocument") + ".pdf"
                    found.kind = .pdfDocument
                    found.title = provider.suggestedName ?? "Shared PDF"
                    found.fileName = name
                    found.fileData = data
                    selectedKind = found.kind
                    draft = found
                    return
                }

                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
                   let imageData = await loadImageData(provider: provider) {
                    found.kind = .receiptImage
                    found.title = provider.suggestedName ?? "Shared Receipt"
                    found.fileName = (provider.suggestedName ?? "receipt") + ".jpg"
                    found.fileData = imageData
                    selectedKind = found.kind
                    draft = found
                    return
                }

                for docType in [UTType.json.identifier, UTType.commaSeparatedText.identifier, UTType.tabSeparatedText.identifier, UTType.plainText.identifier, UTType.data.identifier] {
                    if provider.hasItemConformingToTypeIdentifier(docType),
                       let loaded = await loadFileURLOrData(provider: provider, typeIdentifier: docType) {
                        let name = loaded.fileName ?? provider.suggestedName ?? "statement.csv"
                        let ext = (name as NSString).pathExtension.lowercased()
                        let isStatement = ["csv", "ofx", "qfx"].contains(ext)
                        found.kind = isStatement ? .statementFile : .textNote
                        found.title = (name as NSString).deletingPathExtension
                        found.fileName = name
                        found.fileData = loaded.data
                        if !isStatement, let text = String(data: loaded.data, encoding: .utf8) ?? String(data: loaded.data, encoding: .isoLatin1) {
                            found.text = String(text.prefix(12000))
                        }
                        selectedKind = found.kind
                        draft = found
                        return
                    }
                }

                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let url = await loadURL(provider: provider) {
                    found.kind = .urlLink
                    found.urlString = url.absoluteString
                    found.title = item.attributedTitle?.string ?? (url.host ?? "Shared Link")
                    selectedKind = found.kind
                    draft = found
                    return
                }

                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let text = await loadString(provider: provider) {
                    found.kind = .textNote
                    found.text = text
                    found.title = String(text.split(separator: "\n").first ?? "Shared Note").prefix(40).description
                    selectedKind = found.kind
                    draft = found
                    return
                }
            }
        }

        selectedKind = found.kind
        draft = found
    }

    private func loadDataRepresentation(provider: NSItemProvider, typeIdentifier: String) async -> Data? {
        await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private func loadImageData(provider: NSItemProvider) async -> Data? {
        if let data = await loadDataRepresentation(provider: provider, typeIdentifier: UTType.image.identifier), !data.isEmpty {
            return data
        }
        guard provider.canLoadObject(ofClass: UIImage.self) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                let jpeg = (object as? UIImage)?.jpegData(compressionQuality: 0.86)
                continuation.resume(returning: jpeg)
            }
        }
    }

    private func loadFileURLOrData(provider: NSItemProvider, typeIdentifier: String) async -> (data: Data, fileName: String?)? {
        let suggested = provider.suggestedName
        let fileResult: (data: Data, fileName: String?)? = await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _ in
                if let url, let data = try? Data(contentsOf: url) {
                    continuation.resume(returning: (data, url.lastPathComponent))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
        if let fileResult { return fileResult }
        if let data = await loadDataRepresentation(provider: provider, typeIdentifier: typeIdentifier) {
            return (data, suggested)
        }
        return nil
    }

    private func loadURL(provider: NSItemProvider) async -> URL? {
        if provider.canLoadObject(ofClass: NSURL.self) {
            let loaded: URL? = await withCheckedContinuation { continuation in
                provider.loadObject(ofClass: NSURL.self) { object, _ in
                    let resolved = (object as? URL) ?? ((object as? NSURL) as URL?)
                    continuation.resume(returning: resolved)
                }
            }
            if let loaded { return loaded }
        }
        if let data = await loadDataRepresentation(provider: provider, typeIdentifier: UTType.url.identifier),
           let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
            return URL(string: raw)
        }
        return nil
    }

    private func loadString(provider: NSItemProvider) async -> String? {
        guard provider.canLoadObject(ofClass: NSString.self) else {
            if let data = await loadDataRepresentation(provider: provider, typeIdentifier: UTType.plainText.identifier) {
                return String(data: data, encoding: .utf8)
            }
            return nil
        }
        return await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: NSString.self) { object, _ in
                let text = (object as? String) ?? (object as? NSString).map(String.init)
                continuation.resume(returning: text)
            }
        }
    }
}
