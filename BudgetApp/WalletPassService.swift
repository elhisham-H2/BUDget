import Foundation
import Combine
#if canImport(PassKit)
import PassKit
#endif

@MainActor
final class WalletPassService: ObservableObject {
    static let shared = WalletPassService()

    @Published var canMakeApplePayPayments: Bool = false
    @Published var isWalletLibraryAvailable: Bool = false
    @Published var detectedWalletPassesCount: Int = 0
    @Published var lastStatusMessage: String = "Ready for Apple Pay & Shortcuts"

    private init() {
        refreshWalletCapabilities()
    }

    func refreshWalletCapabilities() {
        #if canImport(PassKit) && (os(iOS) || os(visionOS))
        canMakeApplePayPayments = PKPaymentAuthorizationController.canMakePayments()
        isWalletLibraryAvailable = PKPassLibrary.isPassLibraryAvailable()
        if PKPassLibrary.isPassLibraryAvailable() {
            let library = PKPassLibrary()
            detectedWalletPassesCount = library.passes().count
        }
        lastStatusMessage = canMakeApplePayPayments
            ? "Apple Pay Active • Wallet Ready"
            : "Shortcuts Automation Ready"
        #elseif canImport(PassKit) && os(macOS)
        canMakeApplePayPayments = PKPaymentAuthorizationController.canMakePayments()
        isWalletLibraryAvailable = false
        lastStatusMessage = canMakeApplePayPayments ? "Apple Pay Supported on Mac" : "Manual Card Sync"
        #else
        canMakeApplePayPayments = false
        isWalletLibraryAvailable = false
        lastStatusMessage = "Card Database Active"
        #endif
    }

    func shortcutsWebhookTemplate(for card: WalletCard? = nil) -> String {
        if let card {
            return "budgetapp://add?amount=[ShortcutInput.Amount]&merchant=[ShortcutInput.Merchant]&card=\(card.last4)&autolocate=1"
        }
        return "budgetapp://add?amount=[ShortcutInput.Amount]&merchant=[ShortcutInput.Merchant]&card=[ShortcutInput.Card]&autolocate=1"
    }

    func buildQuickTapURL(amount: Double, merchant: String, cardLast4: String?, location: String?) -> URL? {
        var components = URLComponents()
        components.scheme = "budgetapp"
        components.host = "add"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "amount", value: String(format: "%.2f", amount)),
            URLQueryItem(name: "title", value: merchant)
        ]
        if let cardLast4, !cardLast4.isEmpty {
            items.append(URLQueryItem(name: "card", value: cardLast4))
        }
        if let location, !location.isEmpty {
            items.append(URLQueryItem(name: "location", value: location))
        }
        components.queryItems = items
        return components.url
    }
}
