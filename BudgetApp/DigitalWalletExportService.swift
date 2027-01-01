import Foundation
import Combine
import SwiftUI
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if canImport(PassKit)
import PassKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Builds genuine Wallet `.pkpass` ZIP archives, Apple Wallet pass JSON, Universal JSON (Google/Samsung Wallet),
/// and presents native `PKAddPassesViewController` when signed `.pkpass` data is attached.
enum DigitalWalletExportService {

    // MARK: - Apple Wallet pass.json

    nonisolated static func pkBarcodeFormat(for format: VaultBarcodeFormat) -> String {
        switch format {
        case .qr: return "PKBarcodeFormatQR"
        case .pdf417: return "PKBarcodeFormatPDF417"
        case .aztec: return "PKBarcodeFormatAztec"
        default: return "PKBarcodeFormatCode128"
        }
    }

    nonisolated static func rgbCSS(fromHex hex: String, fallback: (Int, Int, Int) = (31, 41, 55)) -> String {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count == 6, let val = UInt64(clean, radix: 16) else {
            return "rgb(\(fallback.0), \(fallback.1), \(fallback.2))"
        }
        let r = Int((val >> 16) & 0xFF)
        let g = Int((val >> 8) & 0xFF)
        let b = Int(val & 0xFF)
        return "rgb(\(r), \(g), \(b))"
    }

    nonisolated static func buildPassJSON(for item: VaultItem) -> Data? {
        let title = item.title.isEmpty ? item.kind.rawValue : item.title
        let issuer = item.issuer.isEmpty ? title : item.issuer
        let bgRGB = rgbCSS(fromHex: item.colorHex)
        let fgRGB = item.textColorHex.map { rgbCSS(fromHex: $0, fallback: (255, 255, 255)) } ?? "rgb(255, 255, 255)"

        let passStyleKey: String = {
            switch item.kind {
            case .ticket: return "eventTicket"
            case .membership, .giftCard: return "storeCard"
            default: return "generic"
            }
        }()

        var primaryFields: [[String: Any]] = []
        if !item.secondaryValue.isEmpty {
            primaryFields.append([
                "key": "balance",
                "label": item.kind.secondaryLabel ?? "BALANCE",
                "value": item.secondaryValue
            ])
        } else {
            primaryFields.append([
                "key": "title",
                "label": item.kind.rawValue.uppercased(),
                "value": title
            ])
        }

        var secondaryFields: [[String: Any]] = []
        if !item.number.isEmpty {
            secondaryFields.append([
                "key": "memberNumber",
                "label": item.kind.numberLabel.uppercased(),
                "value": item.number
            ])
        }
        if !item.holderName.isEmpty {
            secondaryFields.append([
                "key": "holder",
                "label": "MEMBER",
                "value": item.holderName
            ])
        }

        var headerFields: [[String: Any]] = []
        if let tier = item.tierBadge, !tier.isEmpty {
            headerFields.append([
                "key": "tier",
                "label": "TIER",
                "value": tier
            ])
        }

        var backFields: [[String: Any]] = [
            ["key": "source", "label": "Exported From", "value": "BUDget & Buddy H² Wallet Vault"]
        ]
        if !item.notes.isEmpty {
            backFields.append(["key": "notes", "label": "Notes", "value": item.notes])
        }
        if let expiry = item.expiryDate {
            let df = DateFormatter()
            df.dateStyle = .medium
            backFields.append(["key": "expiry", "label": "Expires", "value": df.string(from: expiry)])
        }

        var root: [String: Any] = [
            "formatVersion": 1,
            "passTypeIdentifier": "pass.ca.sheridancollege.budgetapp",
            "serialNumber": item.id.uuidString,
            "teamIdentifier": "KMS28R8GW2",
            "organizationName": issuer,
            "description": title,
            "logoText": title,
            "backgroundColor": bgRGB,
            "foregroundColor": fgRGB,
            "labelColor": "rgb(218, 224, 236)",
            passStyleKey: [
                "headerFields": headerFields,
                "primaryFields": primaryFields,
                "secondaryFields": secondaryFields,
                "backFields": backFields
            ]
        ]

        let codeValue = item.barcodeValue.isEmpty ? item.number : item.barcodeValue
        if !codeValue.isEmpty {
            let barcodeFormat = pkBarcodeFormat(for: item.barcodeFormat == .none ? .code128 : item.barcodeFormat)
            let barcodeDict: [String: Any] = [
                "message": codeValue,
                "format": barcodeFormat,
                "messageEncoding": "iso-8859-1",
                "altText": item.number.isEmpty ? codeValue : item.number
            ]
            root["barcode"] = barcodeDict
            root["barcodes"] = [barcodeDict]
        }

        return try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    // MARK: - Universal JSON (Google Wallet / Samsung Wallet / Third-Party Wallets)

    nonisolated static func buildUniversalWalletPassJSON(for item: VaultItem) -> Data? {
        let title = item.title.isEmpty ? item.kind.rawValue : item.title
        let issuer = item.issuer.isEmpty ? title : item.issuer
        let barcodeVal = item.barcodeValue.isEmpty ? item.number : item.barcodeValue
        let iso = ISO8601DateFormatter()

        let root: [String: Any] = [
            "schema": "budget-universal-wallet-pass-v1",
            "id": item.id.uuidString,
            "kind": item.kind.rawValue,
            "title": title,
            "issuer": issuer,
            "holderName": item.holderName,
            "memberOrCardNumber": item.number,
            "balanceOrPoints": item.secondaryValue,
            "tierBadge": item.tierBadge ?? "",
            "expiresAt": item.expiryDate.map { iso.string(from: $0) } ?? "",
            "barcode": [
                "value": barcodeVal,
                "format": item.barcodeFormat.rawValue
            ],
            "appleWalletCompatibility": [
                "passStyle": item.kind == .ticket ? "eventTicket" : "storeCard",
                "barcodeFormat": pkBarcodeFormat(for: item.barcodeFormat)
            ],
            "googleWalletLoyaltyObject": [
                "id": "budget.\(item.id.uuidString)",
                "programName": title,
                "issuerName": issuer,
                "accountId": item.number,
                "accountName": item.holderName,
                "loyaltyPoints": [
                    "balance": ["string": item.secondaryValue]
                ],
                "barcode": [
                    "type": item.barcodeFormat == .qr ? "QR_CODE" : "CODE_128",
                    "value": barcodeVal
                ]
            ]
        ]

        return try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    // MARK: - Pass PNG Icons + Pure-Swift Uncompressed ZIP (.pkpass)

    nonisolated static func buildSolidPNG(width: Int, height: Int, hexColor: String) -> Data? {
        let clean = hexColor.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let val = UInt64(clean, radix: 16) ?? 0x1F2937
        let r = CGFloat((val >> 16) & 0xFF) / 255.0
        let g = CGFloat((val >> 8) & 0xFF) / 255.0
        let b = CGFloat(val & 0xFF) / 255.0

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Inner glossy badge accent
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
        let inset = CGFloat(min(width, height)) * 0.22
        ctx.fillEllipse(in: CGRect(x: inset, y: inset, width: CGFloat(width) - inset * 2, height: CGFloat(height) - inset * 2))

        guard let image = ctx.makeImage() else { return nil }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutable as Data
    }

    /// Generates an unsigned `.pkpass` ZIP archive containing `pass.json` + pass PNGs.
    /// Ideal for Pass2U Wallet / WalletPasses on iOS or desktop inspection.
    nonisolated static func buildPKPassArchive(for item: VaultItem) -> Data? {
        if let signed = item.rawSignedPKPassData, !signed.isEmpty {
            return signed
        }
        guard let passJSON = buildPassJSON(for: item) else { return nil }
        let icon1x = buildSolidPNG(width: 29, height: 29, hexColor: item.colorHex) ?? Data([0x89, 0x50, 0x4E, 0x47])
        let icon2x = buildSolidPNG(width: 58, height: 58, hexColor: item.colorHex) ?? icon1x
        let logo1x = buildSolidPNG(width: 120, height: 40, hexColor: item.colorHex) ?? icon2x

        return makeZipArchive(entries: [
            ("pass.json", passJSON),
            ("icon.png", icon1x),
            ("icon@2x.png", icon2x),
            ("logo.png", logo1x)
        ])
    }

    nonisolated static func writeTemporaryExportFile(data: Data, fileName: String) -> URL? {
        let safe = fileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safe.isEmpty ? "wallet-pass.pkpass" : safe)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - Pure Swift ZIP Writer (STORE method + IEEE 802.3 CRC32)

    nonisolated static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            var current = crc ^ UInt32(byte)
            for _ in 0..<8 {
                if (current & 1) == 1 {
                    current = (current >> 1) ^ 0xEDB8_8320
                } else {
                    current >>= 1
                }
            }
            crc = current
        }
        return crc ^ 0xFFFF_FFFF
    }

    nonisolated static func makeZipArchive(entries: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()

        func appendUInt16(_ buffer: inout Data, _ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { buffer.append(contentsOf: $0) }
        }
        func appendUInt32(_ buffer: inout Data, _ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { buffer.append(contentsOf: $0) }
        }

        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)
            let localOffset = UInt32(archive.count)

            // Local file header
            appendUInt32(&archive, 0x0403_4B50)
            appendUInt16(&archive, 20) // version needed
            appendUInt16(&archive, 0)  // flags
            appendUInt16(&archive, 0)  // compression = STORE
            appendUInt16(&archive, 0)  // mod time
            appendUInt16(&archive, 0x5421) // mod date
            appendUInt32(&archive, crc)
            appendUInt32(&archive, size)
            appendUInt32(&archive, size)
            appendUInt16(&archive, UInt16(nameData.count))
            appendUInt16(&archive, 0)  // extra len
            archive.append(nameData)
            archive.append(entry.data)

            // Central directory header
            appendUInt32(&centralDirectory, 0x0201_4B50)
            appendUInt16(&centralDirectory, 20) // version made by
            appendUInt16(&centralDirectory, 20) // version needed
            appendUInt16(&centralDirectory, 0)  // flags
            appendUInt16(&centralDirectory, 0)  // compression = STORE
            appendUInt16(&centralDirectory, 0)  // mod time
            appendUInt16(&centralDirectory, 0x5421) // mod date
            appendUInt32(&centralDirectory, crc)
            appendUInt32(&centralDirectory, size)
            appendUInt32(&centralDirectory, size)
            appendUInt16(&centralDirectory, UInt16(nameData.count))
            appendUInt16(&centralDirectory, 0) // extra len
            appendUInt16(&centralDirectory, 0) // comment len
            appendUInt16(&centralDirectory, 0) // disk start
            appendUInt16(&centralDirectory, 0) // internal attrs
            appendUInt32(&centralDirectory, 0) // external attrs
            appendUInt32(&centralDirectory, localOffset)
            centralDirectory.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory
        appendUInt32(&archive, 0x0605_4B50)
        appendUInt16(&archive, 0) // disk number
        appendUInt16(&archive, 0) // start disk
        appendUInt16(&archive, UInt16(entries.count))
        appendUInt16(&archive, UInt16(entries.count))
        appendUInt32(&archive, cdSize)
        appendUInt32(&archive, cdOffset)
        appendUInt16(&archive, 0) // comment len

        return archive
    }
    // MARK: - Optional Remote Apple Pass Type Signer Endpoint

    static let passSignerEndpointKey = "h2_pkpass_signer_url_v1"

    static var passSignerEndpoint: String {
        get { UserDefaults.standard.string(forKey: passSignerEndpointKey) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: passSignerEndpointKey) }
    }

    static func signAndFetchPKPass(for item: VaultItem) async throws -> Data {
        let rawEndpoint = passSignerEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: rawEndpoint),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw NSError(domain: "DigitalWalletExport", code: 1, userInfo: [NSLocalizedDescriptionKey: "Enter a valid HTTPS Pass Type Signer URL first."])
        }
        guard let payload = buildPassJSON(for: item) else {
            throw NSError(domain: "DigitalWalletExport", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not encode pass.json payload."])
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = payload
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "DigitalWalletExport", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Signer server returned HTTP \(http.statusCode)."])
        }
        #if canImport(PassKit) && (os(iOS) || os(macOS) || os(visionOS))
        _ = try PKPass(data: data)
        #endif
        return data
    }
}

#if os(iOS) && canImport(PassKit)
struct VaultPKPassAddController: UIViewControllerRepresentable {
    let pass: PKPass

    func makeUIViewController(context: Context) -> UIViewController {
        PKAddPassesViewController(pass: pass) ?? UIViewController()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

struct AppleWalletAddButton: UIViewRepresentable {
    var style: PKAddPassButtonStyle = .blackOutline
    var action: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    func makeUIView(context: Context) -> PKAddPassButton {
        let button = PKAddPassButton(addPassButtonStyle: style)
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.addTarget(context.coordinator, action: #selector(Coordinator.didTap), for: .touchUpInside)
        return button
    }

    func updateUIView(_ uiView: PKAddPassButton, context: Context) {
        context.coordinator.action = action
    }

    final class Coordinator: NSObject {
        var action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        @MainActor @objc func didTap() {
            H2Haptic.cardPop()
            action()
        }
    }
}
#endif

extension DigitalWalletExportService {
    @MainActor
    static func openAppleWalletApp() {
        #if canImport(UIKit) && os(iOS)
        if let walletURL = URL(string: "shoebox://") {
            UIApplication.shared.open(walletURL)
        }
        #endif
    }
}

// MARK: - Unified Stocard-Style Apple Wallet Coordinator & Sheet

@MainActor
final class AppleWalletPassPresenter: ObservableObject {
    @Published var previewItem: VaultItem?
    @Published var nativePKPass: PKPassHolder?
    @Published var signingItemId: UUID?
    @Published var errorMessage: String?

    struct PKPassHolder: Identifiable {
        let id = UUID()
        #if os(iOS) && canImport(PassKit)
        let pass: PKPass
        #endif
    }

    func presentAddToAppleWallet(for item: VaultItem) {
        H2Haptic.cardPop()
        #if os(iOS) && canImport(PassKit)
        if let signed = item.rawSignedPKPassData, let pkPass = try? PKPass(data: signed) {
            nativePKPass = PKPassHolder(pass: pkPass)
            return
        }
        if !DigitalWalletExportService.passSignerEndpoint.isEmpty {
            signingItemId = item.id
            Task {
                defer { signingItemId = nil }
                do {
                    let signed = try await DigitalWalletExportService.signAndFetchPKPass(for: item)
                    var updated = item
                    updated.rawSignedPKPassData = signed
                    try SecureVaultStore.shared.upsert(updated)
                    if let pkPass = try? PKPass(data: signed) {
                        H2Haptic.doubleTap()
                        nativePKPass = PKPassHolder(pass: pkPass)
                    } else {
                        previewItem = updated
                    }
                } catch {
                    H2Haptic.failure()
                    errorMessage = error.localizedDescription
                }
            }
            return
        }
        #endif
        previewItem = item
    }
}

private struct AppleWalletPresenterModifier: ViewModifier {
    @EnvironmentObject private var store: AppDataStore
    @ObservedObject var presenter: AppleWalletPassPresenter

    func body(content: Content) -> some View {
        content
            #if os(iOS) && canImport(PassKit)
            .sheet(item: $presenter.nativePKPass) { holder in
                VaultPKPassAddController(pass: holder.pass)
            }
            #endif
            .sheet(item: $presenter.previewItem) { item in
                AppleWalletPassPreviewSheet(item: item) { signedPass in
                    presenter.previewItem = nil
                    #if os(iOS) && canImport(PassKit)
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        presenter.nativePKPass = AppleWalletPassPresenter.PKPassHolder(pass: signedPass)
                    }
                    #endif
                }
                .h2Sheet(store)
            }
            .alert(store.l("Apple Wallet"), isPresented: Binding(
                get: { presenter.errorMessage != nil },
                set: { if !$0 { presenter.errorMessage = nil } }
            )) {
                Button(store.l("OK"), role: .cancel) { presenter.errorMessage = nil }
            } message: {
                Text(presenter.errorMessage ?? "")
            }
    }
}

extension View {
    func appleWalletPresenter(_ presenter: AppleWalletPassPresenter) -> some View {
        modifier(AppleWalletPresenterModifier(presenter: presenter))
    }
}

/// Stocard-style Add to Apple Wallet sheet showing a live Wallet Pass card preview + barcode,
/// 1-tap `.pkpass` import (launches native `PKAddPassesViewController`), `.pkpass` Share/Open-In,
/// Apple Wallet launch, and 1-tap Watch & Widget pinning.
struct AppleWalletPassPreviewSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss

    let item: VaultItem
    #if os(iOS) && canImport(PassKit)
    var onSignedPassReady: (PKPass) -> Void = { _ in }
    #else
    var onSignedPassReady: (Any) -> Void = { _ in }
    #endif

    @State private var pkpassURL: URL?
    @State private var showingFileImporter = false
    @State private var isPinnedToWatch = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var showSignerSetup = false
    @State private var signerEndpointInput = DigitalWalletExportService.passSignerEndpoint
    @State private var isSigning = false

    private var barcodeCGImage: CGImage? {
        let codeValue = item.barcodeValue.isEmpty ? item.number : item.barcodeValue
        let format: VaultBarcodeFormat = item.barcodeFormat == .none ? .code128 : item.barcodeFormat
        return VaultBarcodeService.image(for: codeValue, format: format)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    walletPassPreviewCard

                    if let statusMessage {
                        Label(statusMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }

                    VStack(spacing: 10) {
                        #if os(iOS) && canImport(PassKit)
                        Button {
                            H2Haptic.tap()
                            showingFileImporter = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "wallet.pass.fill")
                                Text(store.l("Add .pkpass to Apple Wallet"))
                            }
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(.black, in: .rect(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.32), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.h2Press)
                        #endif

                        if let pkpassURL {
                            ShareLink(item: pkpassURL, preview: SharePreview("\(item.title.isEmpty ? "Pass" : item.title).pkpass")) {
                                Label(store.l("Open or Share .pkpass"), systemImage: "square.and.arrow.up")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .background(store.activeAccent.primary, in: .rect(cornerRadius: 14, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.h2Press)
                            .simultaneousGesture(TapGesture().onEnded { H2Haptic.tap() })
                        }

                        HStack(spacing: 10) {
                            Button {
                                H2Haptic.tap()
                                DigitalWalletExportService.openAppleWalletApp()
                            } label: {
                                Label(store.l("Open Apple Wallet App"), systemImage: "wallet.bifold.fill")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(H2Theme.primaryText)
                            }
                            .buttonStyle(.h2Press)

                            Button {
                                isPinnedToWatch = SecureVaultStore.shared.togglePinForOpenPass(id: item.id, forcePin: true)
                                H2Haptic.doubleTap()
                                statusMessage = store.l("Pinned to Apple Watch & Home Widgets")
                            } label: {
                                Label(
                                    store.l(isPinnedToWatch ? "Pinned" : "Pin to Watch & Widgets"),
                                    systemImage: isPinnedToWatch ? "checkmark.circle.fill" : "applewatch"
                                )
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(
                                    isPinnedToWatch ? Color.green.opacity(0.22) : H2Theme.obsidianElevated,
                                    in: .rect(cornerRadius: 12, style: .continuous)
                                )
                                .foregroundStyle(isPinnedToWatch ? .green : store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.h2Press)
                        }
                    }

                    DisclosureGroup(store.l("Direct Issuer & Pass Signer Setup"), isExpanded: $showSignerSetup) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.l("Apple requires a signed Pass Type ID certificate (.pkpass) to add directly inside Apple Wallet. Import a signed .pkpass from your card issuer or connect a Pass Signer URL."))
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            TextField("https://your-pass-signer.example/sign", text: $signerEndpointInput)
                                .h2EmailKeyboard()
                                .font(.caption)
                                .padding(10)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))

                            HStack(spacing: 8) {
                                Button(store.l("Save Signer URL")) {
                                    DigitalWalletExportService.passSignerEndpoint = signerEndpointInput
                                    H2Haptic.success()
                                    statusMessage = store.l("Saved Pass Signer URL")
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)

                                if !signerEndpointInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Button {
                                        DigitalWalletExportService.passSignerEndpoint = signerEndpointInput
                                        Task {
                                            isSigning = true
                                            defer { isSigning = false }
                                            do {
                                                let signed = try await DigitalWalletExportService.signAndFetchPKPass(for: item)
                                                var updated = item
                                                updated.rawSignedPKPassData = signed
                                                try SecureVaultStore.shared.upsert(updated)
                                                #if os(iOS) && canImport(PassKit)
                                                let pkPass = try PKPass(data: signed)
                                                H2Haptic.doubleTap()
                                                onSignedPassReady(pkPass)
                                                #endif
                                            } catch {
                                                H2Haptic.failure()
                                                errorMessage = error.localizedDescription
                                            }
                                        }
                                    } label: {
                                        if isSigning { ProgressView().controlSize(.small) }
                                        else { Text(store.l("Sign & Add")) }
                                    }
                                    .font(.caption.bold())
                                    .buttonStyle(.borderedProminent)
                                    .tint(store.activeAccent.primary)
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)
                }
                .padding()
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Add to Apple Wallet"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.l("Cancel")) {
                        H2Haptic.light()
                        dismiss()
                    }
                }
            }
            .onAppear {
                isPinnedToWatch = item.isFavorite || SecureVaultStore.pinnedOpenPassIDs().contains(item.id)
                let baseName = item.title.isEmpty ? "Pass" : item.title
                if let pkData = DigitalWalletExportService.buildPKPassArchive(for: item) {
                    pkpassURL = DigitalWalletExportService.writeTemporaryExportFile(data: pkData, fileName: "\(baseName).pkpass")
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [UTType(filenameExtension: "pkpass") ?? .data]
            ) { result in
                guard case .success(let url) = result else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let raw = try Data(contentsOf: url)
                    #if os(iOS) && canImport(PassKit)
                    let pkPass = try PKPass(data: raw)
                    var updated = item
                    updated.rawSignedPKPassData = raw
                    try SecureVaultStore.shared.upsert(updated)
                    H2Haptic.doubleTap()
                    onSignedPassReady(pkPass)
                    #endif
                } catch {
                    H2Haptic.failure()
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private var walletPassPreviewCard: some View {
        let primary = Color(hex: item.colorHex) ?? store.activeAccent.primary
        let secondary = Color(hex: item.secondaryColorHex ?? item.colorHex) ?? primary.opacity(0.72)
        let ink = item.effectiveTextColor
        let title = item.title.isEmpty ? store.l(item.kind.rawValue) : item.title

        return VStack(spacing: 16) {
            HStack(spacing: 12) {
                if let emoji = item.customEmoji, !emoji.isEmpty {
                    Text(emoji)
                        .font(.title2)
                        .frame(width: 42, height: 42)
                        .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Image(systemName: item.customIcon ?? item.kind.icon)
                        .font(.title3.bold())
                        .frame(width: 42, height: 42)
                        .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                    Text(item.issuer.isEmpty ? store.l(item.kind.rawValue) : item.issuer)
                        .font(.caption.bold())
                        .opacity(0.85)
                }
                Spacer()
                if let badge = item.tierBadge, !badge.isEmpty {
                    Text(badge.uppercased())
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.22), in: Capsule())
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l(item.kind.numberLabel).uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .opacity(0.75)
                    Text(item.number.isEmpty ? (item.barcodeValue.isEmpty ? "—" : item.barcodeValue) : item.number)
                        .font(.system(.subheadline, design: .monospaced, weight: .bold))
                }
                Spacer()
                if !item.secondaryValue.isEmpty {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.l(item.kind.secondaryLabel ?? "Balance").uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .opacity(0.75)
                        Text(item.secondaryValue)
                            .font(.system(.headline, design: .rounded, weight: .heavy))
                    }
                }
            }

            if let cg = barcodeCGImage {
                VStack(spacing: 4) {
                    Image(decorative: cg, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: item.barcodeFormat == .qr || item.barcodeFormat == .aztec ? 130 : 72)
                    Text(item.barcodeValue.isEmpty ? item.number : item.barcodeValue)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.black.opacity(0.82))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .foregroundStyle(ink)
        .padding(20)
        .background(
            LinearGradient(colors: [primary, secondary], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.24), lineWidth: 1)
        )
        .shadow(color: primary.opacity(0.35), radius: 16, y: 8)
    }
}

/// Sheet presenting zero-download 1-tap Apple Watch & Lock/Home Widget pinning,
/// native Apple Wallet (`PKAddPassesViewController` when signed `.pkpass` data is attached),
/// and optional collapsed file exports (.pkpass / Universal JSON / PNG) plus quick copy.
struct WalletPassExportSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let item: VaultItem
    let passImageURL: URL?

    @State private var pkpassURL: URL?
    @State private var universalJSONURL: URL?
    @State private var copiedNote: String?
    @State private var showingPKAddPass = false
    @State private var showingAttachSignedPKPass = false
    @State private var attachError: String?
    @State private var isPinnedToWatchAndWidgets = false
    @State private var watchPinConfirmation: String?
    @State private var showFileExports = false
    @State private var signerURLInput = DigitalWalletExportService.passSignerEndpoint
    @State private var isSigningRemotePass = false
    @State private var showSignerConfig = false

    #if os(iOS) && canImport(PassKit)
    private var nativeSignedPass: PKPass? {
        guard let signed = item.rawSignedPKPassData else { return nil }
        return try? PKPass(data: signed)
    }
    #endif

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    instantWalletPinCard
                    appleWalletCard
                    quickCopyCard
                    otherEWalletsDisclosureCard
                }
                .padding()
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Apple Wallet, Watch & Widgets"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
            .onAppear {
                isPinnedToWatchAndWidgets = item.isFavorite || SecureVaultStore.pinnedOpenPassIDs().contains(item.id)
                prepareExportFiles()
            }
            #if os(iOS) && canImport(PassKit)
            .sheet(isPresented: $showingPKAddPass) {
                if let nativeSignedPass {
                    VaultPKPassAddController(pass: nativeSignedPass)
                }
            }
            #endif
            .fileImporter(
                isPresented: $showingAttachSignedPKPass,
                allowedContentTypes: [UTType(filenameExtension: "pkpass") ?? .data]
            ) { result in
                guard case .success(let url) = result else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let raw = try Data(contentsOf: url)
                    #if canImport(PassKit)
                    _ = try PKPass(data: raw)
                    #endif
                    var updated = item
                    updated.rawSignedPKPassData = raw
                    try SecureVaultStore.shared.upsert(updated)
                    pkpassURL = DigitalWalletExportService.writeTemporaryExportFile(data: raw, fileName: "\(item.title.isEmpty ? "pass" : item.title).pkpass")
                    attachError = nil
                    showingPKAddPass = true
                } catch {
                    attachError = store.l("Could not attach signed .pkpass: ") + error.localizedDescription
                }
            }
        }
    }

    private var headerCard: some View {
        HalalCard {
            HStack(spacing: 12) {
                Image(systemName: item.kind.icon)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                    .frame(width: 44, height: 44)
                    .background(store.activeAccent.primary.opacity(0.18), in: .rect(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title.isEmpty ? store.l(item.kind.rawValue) : item.title)
                        .font(.headline)
                    Text(item.number.isEmpty ? store.l(item.kind.rawValue) : item.number)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isPinnedToWatchAndWidgets {
                    Label(store.l("Pinned"), systemImage: "checkmark.circle.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.green)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.green.opacity(0.16), in: Capsule())
                }
            }
        }
    }

    private var instantWalletPinCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(store.l("1-Tap Instant Access (No Files)"), systemImage: "bolt.fill")
                    .font(.headline)
                    .foregroundStyle(store.activeAccent.inkHighlight)

                Button {
                    H2Haptic.success()
                    isPinnedToWatchAndWidgets = SecureVaultStore.shared.togglePinForOpenPass(id: item.id, forcePin: true)
                    watchPinConfirmation = store.l("Pinned to Apple Watch & Watch Face")
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isPinnedToWatchAndWidgets ? "checkmark.circle.fill" : "applewatch")
                        Text(store.l(isPinnedToWatchAndWidgets ? "PINNED TO WATCH" : "Pin to Apple Watch & Watch Face"))
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(
                        LinearGradient(
                            colors: isPinnedToWatchAndWidgets ? [.green, .mint.opacity(0.85)] : [store.activeAccent.primary, store.activeAccent.deepTint],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: .rect(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.h2Press)

                Button {
                    H2Haptic.success()
                    isPinnedToWatchAndWidgets = SecureVaultStore.shared.togglePinForOpenPass(id: item.id, forcePin: true)
                    watchPinConfirmation = store.l("Pinned to Lock & Home Screen Widget")
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isPinnedToWatchAndWidgets ? "checkmark.seal.fill" : "rectangle.stack.badge.plus")
                        Text(store.l(isPinnedToWatchAndWidgets ? "PINNED TO WIDGETS" : "Pin to Lock & Home Screen Widget"))
                    }
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(store.activeAccent.primary.opacity(0.18), in: .rect(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)

                if let watchPinConfirmation {
                    Label(watchPinConfirmation, systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }
            }
        }
    }

    private var appleWalletCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(store.l("Apple Wallet"), systemImage: "wallet.pass.fill")
                    .font(.headline)

                #if os(iOS) && canImport(PassKit)
                if nativeSignedPass != nil {
                    Button {
                        H2Haptic.success()
                        showingPKAddPass = true
                    } label: {
                        Label(store.l("Add Directly to Apple Wallet"), systemImage: "plus.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(.black, in: .rect(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(0.28), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.h2Press)
                } else if !signerURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        H2Haptic.tap()
                        isSigningRemotePass = true
                        Task {
                            defer { isSigningRemotePass = false }
                            do {
                                let signed = try await DigitalWalletExportService.signAndFetchPKPass(for: item)
                                var updated = item
                                updated.rawSignedPKPassData = signed
                                try SecureVaultStore.shared.upsert(updated)
                                pkpassURL = DigitalWalletExportService.writeTemporaryExportFile(data: signed, fileName: "\(item.title.isEmpty ? "pass" : item.title).pkpass")
                                attachError = nil
                                showingPKAddPass = true
                            } catch {
                                attachError = error.localizedDescription
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isSigningRemotePass {
                                ProgressView().controlSize(.small).tint(.white)
                            } else {
                                Image(systemName: "plus.circle.fill")
                            }
                            Text(store.l("Sign & Add to Apple Wallet"))
                                .font(.subheadline.bold())
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(.black, in: .rect(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.h2Press)
                    .disabled(isSigningRemotePass)
                } else {
                    Button {
                        H2Haptic.tap()
                        DigitalWalletExportService.openAppleWalletApp()
                    } label: {
                        Label(store.l("Open Apple Wallet App"), systemImage: "wallet.pass.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(.black, in: .rect(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(0.28), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.h2Press)

                    Text(store.l("iOS Apple Wallet requires a merchant/Apple Pass Type certificate signature for direct .pkpass import. Open Apple Wallet directly or attach a signed .pkpass below."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                #endif

                Button {
                    showingAttachSignedPKPass = true
                } label: {
                    Label(store.l("Attach Official Signed .pkpass"), systemImage: "doc.badge.plus")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(H2Theme.primaryText)
                }
                .buttonStyle(.plain)

                DisclosureGroup(store.l("Optional Remote Pass Type Signer"), isExpanded: $showSignerConfig) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("https://your-pass-signer.example/sign", text: $signerURLInput)
                            .h2EmailKeyboard()
                            .font(.caption)
                            .padding(9)
                            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 8))
                        Button(store.l("Save Signer URL")) {
                            DigitalWalletExportService.passSignerEndpoint = signerURLInput
                            H2Haptic.success()
                        }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                    }
                    .padding(.top, 6)
                }
                .font(.caption.bold())
                .foregroundStyle(.secondary)

                if let attachError {
                    Text(attachError)
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private var quickCopyCard: some View {
        HalalCard {
            VStack(alignment: .leading, spacing: 8) {
                Label(store.l("Quick Copy"), systemImage: "doc.on.doc.fill")
                    .font(.headline)

                if !item.number.isEmpty {
                    copyButton(label: store.l(item.kind.numberLabel), value: item.number)
                }
                if !item.barcodeValue.isEmpty {
                    copyButton(label: store.l("Barcode Value"), value: item.barcodeValue)
                }
                if !item.secondaryValue.isEmpty {
                    copyButton(label: store.l(item.kind.secondaryLabel ?? "Balance"), value: item.secondaryValue)
                }

                if let copiedNote {
                    Label(copiedNote, systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }
            }
        }
    }

    private var otherEWalletsDisclosureCard: some View {
        HalalCard {
            DisclosureGroup(
                store.l("Other Wallets & File Export (.pkpass / JSON)"),
                isExpanded: $showFileExports
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.l("Optional file exports for Pass2U Wallet, WalletPasses, Google Wallet Photo Import, Samsung Wallet, or desktop backup."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)

                    if let pkpassURL {
                        ShareLink(item: pkpassURL, preview: SharePreview("\(item.title).pkpass")) {
                            Label(store.l("Export .pkpass (Pass2U / WalletPasses)"), systemImage: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(store.activeAccent.primary.opacity(0.20), in: .rect(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .buttonStyle(.plain)
                    }

                    if let universalJSONURL {
                        ShareLink(item: universalJSONURL, preview: SharePreview("\(item.title)-wallet.json")) {
                            Label(store.l("Export Universal Wallet Pass JSON"), systemImage: "curlybraces")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(H2Theme.primaryText)
                        }
                        .buttonStyle(.plain)
                    }

                    if let passImageURL {
                        ShareLink(item: passImageURL, preview: SharePreview(item.title)) {
                            Label(store.l("Export High-Res Pass Card PNG"), systemImage: "photo.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(H2Theme.primaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .font(.subheadline.bold())
        }
    }

    private func copyButton(label: String, value: String) -> some View {
        Button {
            #if canImport(UIKit)
            UIPasteboard.general.string = value
            #endif
            H2Haptic.success()
            copiedNote = "\(label): \(store.l("Copied"))"
        } label: {
            HStack {
                Text(label).font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                Text(value).font(.caption.monospacedDigit()).foregroundStyle(H2Theme.primaryText).lineLimit(1)
                Image(systemName: "doc.on.doc").font(.caption2).foregroundStyle(store.activeAccent.inkHighlight)
            }
            .padding(10)
            .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func prepareExportFiles() {
        let baseName = item.title.isEmpty ? "Pass" : item.title
        if let pkData = DigitalWalletExportService.buildPKPassArchive(for: item) {
            pkpassURL = DigitalWalletExportService.writeTemporaryExportFile(data: pkData, fileName: "\(baseName).pkpass")
        }
        if let uniData = DigitalWalletExportService.buildUniversalWalletPassJSON(for: item) {
            universalJSONURL = DigitalWalletExportService.writeTemporaryExportFile(data: uniData, fileName: "\(baseName)-wallet.json")
        }
    }
}
