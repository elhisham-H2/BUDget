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

    // MARK: - Shortcuts Transaction Automation Recipe

    /// Names of the Shortcuts variables the user inserts (they are *not* typed as text).
    static let amountVariableName = "Numbers"
    static let merchantVariableName = "URL Encoded Text"

    /// Copyable base URL with empty `amount=` / `title=` slots. Shortcuts never fills in literal
    /// placeholder text, so the user places the cursor in each slot and inserts the variable.
    func shortcutsBaseURL(for card: WalletCard? = nil) -> String {
        var url = "budgetapp://add?amount=&title="
        if let card, !card.last4.isEmpty {
            url += "&card=\(card.last4)"
        }
        return url + "&autolocate=1"
    }

    /// Human-readable preview showing where each variable goes, e.g.
    /// `budgetapp://add?amount=⟨Numbers⟩&title=⟨URL Encoded Text⟩&card=1234&autolocate=1`.
    func shortcutsURLPreview(for card: WalletCard? = nil) -> String {
        shortcutsBaseURL(for: card)
            .replacingOccurrences(of: "amount=&", with: "amount=⟨\(Self.amountVariableName)⟩&")
            .replacingOccurrences(of: "title=&", with: "title=⟨\(Self.merchantVariableName)⟩&")
    }

    struct ShortcutRecipeStep: Identifiable, Hashable {
        let id: Int
        let title: String
        let detail: String
    }

    /// The short recipe: BUDget's own action logs every tap in the background.
    func automaticRecipeSteps(for card: WalletCard? = nil) -> [ShortcutRecipeStep] {
        let cardText = card.map { "your \($0.nickname) card (••\($0.last4))" } ?? "the card(s) you want to track"
        return [
            ShortcutRecipeStep(id: 1, title: "Create the automation", detail: "Open Shortcuts → Automation → + → Transaction. Choose \(cardText), pick \"Run Immediately\", then tap Next → New Blank Automation."),
            ShortcutRecipeStep(id: 2, title: "Add \"Log Apple Pay Purchase\"", detail: "Search for BUDget and add Log Apple Pay Purchase."),
            ShortcutRecipeStep(id: 3, title: "Fill in the three blanks", detail: "Tap Amount, choose Shortcut Input, tap it again and pick Amount. Do the same for Merchant, then for Card pick Card or Pass."),
            ShortcutRecipeStep(id: 4, title: "Done", detail: "Every Apple Pay tap is now logged by itself, without opening BUDget.")
        ]
    }

    /// Step-by-step recipe for a Wallet "Transaction" automation that passes real values to BUDget.
    func shortcutsRecipeSteps(for card: WalletCard? = nil) -> [ShortcutRecipeStep] {
        let cardText = card.map { "your \($0.nickname) card (••\($0.last4))" } ?? "the card(s) you want to track"
        return [
            ShortcutRecipeStep(
                id: 1,
                title: "Create the automation",
                detail: "Open Shortcuts → Automation → + → Transaction. Choose \(cardText), pick \"Run Immediately\", then tap Next → New Blank Automation."
            ),
            ShortcutRecipeStep(
                id: 2,
                title: "Add \"Get Numbers from Input\"",
                detail: "Search for Get Numbers from Input and add it. Tap its input and choose Shortcut Input, then tap Shortcut Input again and pick Amount. This turns \"CA$12.50\" into a plain number."
            ),
            ShortcutRecipeStep(
                id: 3,
                title: "Add \"URL Encode\"",
                detail: "Add URL Encode. Tap its input, choose Shortcut Input, then pick Merchant. This makes names like \"Tim Hortons #123\" safe inside a link."
            ),
            ShortcutRecipeStep(
                id: 4,
                title: "Add \"Open URLs\" and paste the link",
                detail: "Add Open URLs and paste the copied link: \(shortcutsBaseURL(for: card))"
            ),
            ShortcutRecipeStep(
                id: 5,
                title: "Insert the variables",
                detail: "Put the cursor right after amount= and tap the \"\(Self.amountVariableName)\" variable in the bar above the keyboard. Then put it right after title= and insert \"\(Self.merchantVariableName)\". Don't type the names — they must appear as blue variable bubbles."
            ),
            ShortcutRecipeStep(
                id: 6,
                title: "Test it",
                detail: "Tap the play button at the bottom. BUDget opens with the amount and merchant filled in. If the amount is missing or zero, nothing is logged and BUDget tells you why."
            )
        ]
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
