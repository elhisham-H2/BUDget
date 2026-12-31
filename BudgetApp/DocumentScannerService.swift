import SwiftUI
import Combine
import CryptoKit
import PDFKit
import UniformTypeIdentifiers
#if canImport(Vision)
import Vision
#endif
#if canImport(VisionKit) && os(iOS)
import VisionKit
#endif
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Encrypted Document Locker Models

nonisolated enum DocumentCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case receipt = "Receipt / Tax"
    case identity = "ID / Passport"
    case contract = "Contract / Lease"
    case medical = "Medical / Insurance"
    case statement = "Bank Statement"
    case other = "Other Document"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .receipt: return "doc.text.image"
        case .identity: return "person.text.rectangle"
        case .contract: return "doc.richtext"
        case .medical: return "cross.case"
        case .statement: return "building.columns"
        case .other: return "folder.fill"
        }
    }
}

nonisolated struct EncryptedDocumentRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var category: DocumentCategory = .other
    var extractedText: String = ""
    var pageCount: Int = 1
    var fileSizeBytes: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}

// MARK: - PDF + Vision OCR Pipeline

nonisolated enum DocumentOCRPipeline {
    static func recognizeText(fromImagesData imagesData: [Data]) async -> String {
        #if canImport(Vision)
        var pages: [String] = []
        for data in imagesData {
            if let text = await ReceiptLineParser.recognizeText(from: data), !text.isEmpty {
                pages.append(text)
            }
        }
        return pages.joined(separator: "\n\n---\n\n")
        #else
        return ""
        #endif
    }

    static func buildPDF(fromImageDataList imagesData: [Data]) -> Data? {
        #if canImport(PDFKit) && canImport(UIKit)
        let pdf = PDFDocument()
        for (idx, data) in imagesData.enumerated() {
            if let uiImage = UIImage(data: data), let page = PDFPage(image: uiImage) {
                pdf.insert(page, at: idx)
            }
        }
        return pdf.pageCount > 0 ? pdf.dataRepresentation() : nil
        #else
        return nil
        #endif
    }

    static func extractText(fromPDFData data: Data) -> (text: String, pageCount: Int) {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(data: data) else { return ("", 1) }
        var chunks: [String] = []
        for i in 0..<doc.pageCount {
            if let s = doc.page(at: i)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                chunks.append(s)
            }
        }
        return (chunks.joined(separator: "\n"), max(1, doc.pageCount))
        #else
        return ("", 1)
        #endif
    }
}

// MARK: - AES-256-GCM Encrypted Document Locker Store

@MainActor
final class EncryptedDocLocker: ObservableObject {
    static let shared = EncryptedDocLocker()

    @Published private(set) var records: [EncryptedDocumentRecord] = []

    private let keychainAccount = "h2_encrypted_doc_locker_key_v1"

    private var lockerFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("H2DocLocker", isDirectory: true)
    }

    private var indexURL: URL {
        lockerFolder.appendingPathComponent("docs_index.sealed")
    }

    private func fileURL(for id: UUID) -> URL {
        lockerFolder.appendingPathComponent("\(id.uuidString).pdf.sealed")
    }

    private init() {
        loadIndex()
    }

    func search(_ query: String) -> [EncryptedDocumentRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return records }
        return records.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.category.rawValue.localizedCaseInsensitiveContains(trimmed)
                || $0.extractedText.localizedCaseInsensitiveContains(trimmed)
        }
    }

    @discardableResult
    func saveDocument(
        title: String,
        category: DocumentCategory = .other,
        pdfData: Data,
        extractedText: String? = nil,
        pageCount: Int? = nil
    ) throws -> EncryptedDocumentRecord {
        let key = try loadOrCreateKey()
        if !FileManager.default.fileExists(atPath: lockerFolder.path) {
            try FileManager.default.createDirectory(at: lockerFolder, withIntermediateDirectories: true)
        }
        guard let sealed = try AES.GCM.seal(pdfData, using: key).combined else {
            throw VaultError.encryptionFailed
        }

        let pdfInfo = DocumentOCRPipeline.extractText(fromPDFData: pdfData)
        let finalText = (extractedText?.isEmpty == false) ? (extractedText ?? "") : pdfInfo.text
        let finalPages = pageCount ?? pdfInfo.pageCount

        let record = EncryptedDocumentRecord(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Scanned Document" : title,
            category: category,
            extractedText: finalText,
            pageCount: finalPages,
            fileSizeBytes: pdfData.count
        )

        let dest = fileURL(for: record.id)
        #if os(iOS) || os(visionOS)
        try sealed.write(to: dest, options: [.atomic, .completeFileProtection])
        #else
        try sealed.write(to: dest, options: [.atomic])
        #endif
        var url = dest
        var res = URLResourceValues()
        res.isExcludedFromBackup = true
        try? url.setResourceValues(res)

        records.insert(record, at: 0)
        try saveIndex()
        return record
    }

    func decryptedPDFData(for id: UUID) -> Data? {
        guard let sealed = try? Data(contentsOf: fileURL(for: id)),
              let key = try? loadOrCreateKey(),
              let box = try? AES.GCM.SealedBox(combined: sealed) else {
            return nil
        }
        return try? AES.GCM.open(box, using: key)
    }

    func delete(id: UUID) {
        records.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: fileURL(for: id))
        try? saveIndex()
    }

    func eraseAll() {
        for rec in records {
            try? FileManager.default.removeItem(at: fileURL(for: rec.id))
        }
        records = []
        try? FileManager.default.removeItem(at: indexURL)
    }

    private func loadIndex() {
        guard FileManager.default.fileExists(atPath: indexURL.path),
              let sealed = try? Data(contentsOf: indexURL),
              let key = try? loadOrCreateKey(),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(box, using: key),
              let decoded = try? JSONDecoder().decode([EncryptedDocumentRecord].self, from: plain) else {
            return
        }
        records = decoded
    }

    private func saveIndex() throws {
        let key = try loadOrCreateKey()
        if !FileManager.default.fileExists(atPath: lockerFolder.path) {
            try FileManager.default.createDirectory(at: lockerFolder, withIntermediateDirectories: true)
        }
        let data = try JSONEncoder().encode(records)
        guard let sealed = try AES.GCM.seal(data, using: key).combined else {
            throw VaultError.encryptionFailed
        }
        #if os(iOS) || os(visionOS)
        try sealed.write(to: indexURL, options: [.atomic, .completeFileProtection])
        #else
        try sealed.write(to: indexURL, options: [.atomic])
        #endif
    }

    private func loadOrCreateKey() throws -> SymmetricKey {
        if let existing = PrivateKeychain.read(keychainAccount), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let fresh = SymmetricKey(size: .bits256)
        let raw = fresh.withUnsafeBytes { Data($0) }
        PrivateKeychain.write(raw, keychainAccount)
        return fresh
    }
}

// MARK: - VisionKit Document Camera Bridge (iOS)

#if canImport(VisionKit) && os(iOS)
struct DocumentCameraScannerView: UIViewControllerRepresentable {
    var onComplete: ([Data]) -> Void
    var onCancel: () -> Void

    static var isSupported: Bool {
        VNDocumentCameraViewController.isSupported
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onComplete: ([Data]) -> Void
        let onCancel: () -> Void

        init(onComplete: @escaping ([Data]) -> Void, onCancel: @escaping () -> Void) {
            self.onComplete = onComplete
            self.onCancel = onCancel
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var pages: [Data] = []
            for idx in 0..<scan.pageCount {
                let image = scan.imageOfPage(at: idx)
                if let jpeg = image.jpegData(compressionQuality: 0.85) {
                    pages.append(jpeg)
                }
            }
            onComplete(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onCancel()
        }
    }
}
#endif

// MARK: - Encrypted Document Locker View

struct EncryptedDocLockerView: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var locker = EncryptedDocLocker.shared

    @State private var searchText = ""
    @State private var showingScanner = false
    @State private var showingPDFImporter = false
    @State private var isProcessing = false
    @State private var previewRecord: EncryptedDocumentRecord? = nil
    @State private var errorMessage: String? = nil

    private var visibleDocs: [EncryptedDocumentRecord] {
        locker.search(searchText)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 14) {
                        HStack(spacing: 10) {
                            #if canImport(VisionKit) && os(iOS)
                            if DocumentCameraScannerView.isSupported {
                                Button {
                                    showingScanner = true
                                } label: {
                                    Label(store.l("Scan Document"), systemImage: "doc.viewfinder.fill")
                                        .font(.subheadline.bold())
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(store.activeAccent.primary)
                            }
                            #endif

                            Button {
                                showingPDFImporter = true
                            } label: {
                                Label(store.l("Import PDF"), systemImage: "doc.badge.plus")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(store.activeAccent.inkHighlight)
                        }

                        if isProcessing {
                            ProgressView(store.l("Encrypting & extracting searchable text…"))
                                .padding()
                        }

                        if visibleDocs.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "lock.doc.fill")
                                    .font(.largeTitle)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                                Text(store.l("Encrypted PDF Locker"))
                                    .h2Heading()
                                Text(store.l("Scanned receipts, IDs, contracts, and statements stay encrypted on-device with AES-256-GCM and full OCR text search."))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(24)
                            .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                        } else {
                            ForEach(visibleDocs) { doc in
                                HStack(spacing: 12) {
                                    Image(systemName: doc.category.icon)
                                        .font(.title3)
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                        .frame(width: 40, height: 40)
                                        .background(store.activeAccent.primary.opacity(0.18))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(doc.title)
                                            .font(.headline.bold())
                                        Text("\(store.l(doc.category.rawValue)) • \(doc.pageCount)p • \(ByteCountFormatter.string(fromByteCount: Int64(doc.fileSizeBytes), countStyle: .file))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if !doc.extractedText.isEmpty {
                                            Text(doc.extractedText)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    Button {
                                        previewRecord = doc
                                    } label: {
                                        Image(systemName: "eye.fill")
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                    }
                                    .buttonStyle(.bordered)

                                    Button(role: .destructive) {
                                        locker.delete(id: doc.id)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding()
                                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                            }
                        }
                    }
                    .h2ReadableWidth()
                    .padding()
                }
                .searchable(text: $searchText, prompt: store.l("Search document titles & OCR text"))
            }
            .navigationTitle(store.l("Document Locker"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            #if canImport(VisionKit) && os(iOS)
            .fullScreenCover(isPresented: $showingScanner) {
                DocumentCameraScannerView(
                    onComplete: { pages in
                        showingScanner = false
                        guard !pages.isEmpty else { return }
                        Task {
                            isProcessing = true
                            let ocr = await DocumentOCRPipeline.recognizeText(fromImagesData: pages)
                            if let pdfData = DocumentOCRPipeline.buildPDF(fromImageDataList: pages) {
                                let titleGuess = ocr.split(separator: "\n").first.map { String($0.prefix(40)) } ?? "Scanned Document"
                                _ = try? locker.saveDocument(title: titleGuess, category: .other, pdfData: pdfData, extractedText: ocr, pageCount: pages.count)
                            }
                            isProcessing = false
                        }
                    },
                    onCancel: { showingScanner = false }
                )
                .ignoresSafeArea()
            }
            #endif
            .fileImporter(isPresented: $showingPDFImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    do {
                        _ = try locker.saveDocument(title: url.deletingPathExtension().lastPathComponent, category: .other, pdfData: data)
                        H2Haptic.success()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            .sheet(item: $previewRecord) { rec in
                EncryptedPDFPreviewSheet(record: rec).environmentObject(store)
            }
            .alert(store.l("Document Locker"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button(store.l("OK"), role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

private struct EncryptedPDFPreviewSheet: View {
    @EnvironmentObject var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let record: EncryptedDocumentRecord

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let data = EncryptedDocLocker.shared.decryptedPDFData(for: record.id) {
                    #if canImport(UIKit)
                    PDFKitRepresentedView(data: data)
                    #else
                    Text("\(record.title) (\(record.pageCount) pages)")
                    #endif
                } else {
                    Text(store.l("Could not decrypt document."))
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle(record.title)
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Done")) { dismiss() } }
            }
        }
    }
}

#if canImport(UIKit)
private struct PDFKitRepresentedView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document == nil {
            uiView.document = PDFDocument(data: data)
        }
    }
}
#endif
