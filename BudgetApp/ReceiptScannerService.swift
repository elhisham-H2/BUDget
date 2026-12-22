import Foundation
import Vision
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
            return "Could not decode the selected image."
        case .noTextDetected:
            return "No readable receipt text was detected in this photo."
        }
    }
}

enum ReceiptScannerService {
    static func recognizeText(from imageData: Data) async throws -> String {
        let cgImage: CGImage? = {
            #if canImport(UIKit)
            return UIImage(data: imageData)?.cgImage
            #elseif canImport(AppKit)
            if let nsImage = NSImage(data: imageData) {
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

        return try await Task.detached(priority: .userInitiated) {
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
