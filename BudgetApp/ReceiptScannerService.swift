import Foundation
import Vision
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum ReceiptScannerError: LocalizedError {
    case invalidImage
    case noTextDetected

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "Could not decode the selected receipt image or PDF."
        case .noTextDetected:
            return "No readable receipt text was detected in this file."
        }
    }
}

enum ReceiptScannerService {
    static func recognizeText(from data: Data) async throws -> String {
        if data.starts(with: Data("%PDF".utf8)) {
            return try await recognizeTextFromPDF(data)
        }
        let cgImage: CGImage? = {
            #if canImport(UIKit)
            return UIImage(data: data)?.cgImage
            #elseif canImport(AppKit)
            if let nsImage = NSImage(data: data) {
                var rect = NSRect(origin: .zero, size: nsImage.size)
                return nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil)
            }
            return nil
            #else
            return nil
            #endif
        }()

        guard let cgImage else {
            throw ReceiptScannerError.invalidImage
        }
        return try await recognizeText(from: cgImage)
    }

    static func recognizeTextFromPDF(_ pdfData: Data) async throws -> String {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(data: pdfData), doc.pageCount > 0 else {
            throw ReceiptScannerError.invalidImage
        }
        var extracted = ""
        let limit = min(doc.pageCount, 5)
        for index in 0..<limit {
            if let page = doc.page(at: index), let pageText = page.string, !pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                extracted += (extracted.isEmpty ? "" : "\n") + pageText
            }
        }
        if !extracted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return extracted
        }
        var ocrPages: [String] = []
        for index in 0..<limit {
            guard let page = doc.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale: CGFloat = 2.0
            let width = max(1, Int(bounds.width * scale))
            let height = max(1, Int(bounds.height * scale))
            guard let ctx = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx)
            if let cg = ctx.makeImage(), let text = try? await recognizeText(from: cg) {
                ocrPages.append(text)
            }
        }
        let joined = ocrPages.joined(separator: "\n")
        if joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ReceiptScannerError.noTextDetected
        }
        return joined
        #else
        throw ReceiptScannerError.invalidImage
        #endif
    }

    private static func recognizeText(from cgImage: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])

            let observations = request.results ?? []
            let lines = observations.compactMap { $0.topCandidates(1).first?.string }
            let joined = lines.joined(separator: "\n")
            if joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw ReceiptScannerError.noTextDetected
            }
            return joined
        }.value
    }
}
