import AppIntents
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// Shortcuts automations that log money by themselves, without opening the app.

nonisolated enum AutomaticLoggingError: Error, CustomLocalizedStringResourceConvertible {
    case noAmount
    case notATransfer

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noAmount: return "There was no amount, so nothing was logged."
        case .notATransfer: return "This isn't a completed e-Transfer, so nothing was logged."
        }
    }
}

@MainActor
private func logAutomatically(_ action: WidgetPendingAction) async {
    BudgetSharedBridge.enqueueAction(action)
    await LiveActivityLook.record(title: action.title ?? "", amount: action.amount ?? 0, isIncome: action.isIncome ?? false)
    #if canImport(WidgetKit)
    WidgetCenter.shared.reloadAllTimelines()
    #endif
    // If the app is open it adds this right away. Otherwise it does so the next time it opens.
    NotificationCenter.default.post(name: H2LiveActivityEvents.actionQueued, object: nil)
}

/// For Shortcuts → Automation → Transaction, which runs on every Apple Pay tap.
struct LogApplePayPurchaseIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Apple Pay Purchase"
    static var description = IntentDescription("Logs an Apple Pay purchase in the background. Use it in a Transaction automation.")

    @Parameter(title: "Amount") var amount: String
    @Parameter(title: "Merchant") var merchant: String?
    @Parameter(title: "Card") var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant) paid with \(\.$card)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let value = AppDataStore.parseIncomingAmount(amount), value > 0 else { throw AutomaticLoggingError.noAmount }
        let name = merchant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        await logAutomatically(WidgetPendingAction(
            kind: .logTransaction,
            title: name.isEmpty ? "Apple Pay Purchase" : name,
            amount: value,
            isIncome: false,
            notes: "Logged via Apple Pay",
            cardHint: card,
            paymentMethod: PaymentMethod.applePay.rawValue
        ))
        return .result()
    }
}

/// For Shortcuts → Automation → Notification, when a bank app says a card was used.
struct LogBankAlertIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Bank Alert"
    static var description = IntentDescription("Reads a purchase notification from your bank and logs the store and amount. Use it in a Notification automation for each bank app.")

    @Parameter(title: "Alert") var alert: String
    @Parameter(title: "Card", description: "The card's name in BUDget, like KOHO") var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log the purchase in \(\.$alert) on \(\.$card)")
    }

    /// Alerts that aren't about money moving are skipped without an error, so the automation stays quiet.
    @MainActor
    func perform() async throws -> some IntentResult {
        if let found = BankAlert.parse(alert) { await logAutomatically(found.pendingAction(card: card)) }
        return .result()
    }
}

/// A purchase or deposit read from a bank's notification.
struct BankAlert: Equatable, Sendable {
    static let note = "Logged from a bank alert"
    var amount: Double
    var store: String
    var isIncoming = false

    func pendingAction(card: String?) -> WidgetPendingAction {
        WidgetPendingAction(kind: .logTransaction, title: store, amount: amount, isIncome: isIncoming, notes: Self.note, cardHint: card, paymentMethod: (isIncoming ? PaymentMethod.eTransfer : .debit).rawValue)
    }

    static func parse(_ text: String) -> BankAlert? {
        let normalizedNewlines = text
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let clean = normalizedNewlines.replacingOccurrences(of: "\n", with: " ")
        let lower = clean.lowercased()
        let skipped = ["declined", "was not completed", "couldn't be", "verification code", "passcode", "one-time", "security code", "payment received", "payment of", "balance for account", "last 5 transactions", "statement is", "payment is due", "refund pending"]
        guard !skipped.contains(where: lower.contains) else { return nil }
        let money = #"\$\s?([0-9][0-9,]*\.?[0-9]{0,2})"#
        func match(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let found = regex.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)) else { return nil }
            return (1..<found.numberOfRanges).map { Range(found.range(at: $0), in: clean).map { String(clean[$0]) } ?? "" }
        }
        func value(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "."))).flatMap { $0 > 0 ? $0 : nil } }
        let ending = #"(?=\.\s|\.?$|\s+on\s|\s+was\s|\s+using\s|\s+with your\s|,\s)"#
        for pattern in [#"(?:spent|purchase of|purchase for|transaction of|transaction for|charged|authorized for|used for|charge of)\s+"# + money + #"[^$]*?\s(?:at|from|to)\s+(.+?)"# + ending] {
            if let found = match(pattern), let amount = value(found[0]) { return BankAlert(amount: amount, store: tidy(found[1])) }
        }
        // "Your card was used at STORE for $5.00"
        if let found = match(#"(?:used|purchase|charge)\s+at\s+(.+?)\s+for\s+"# + money), let amount = value(found[1]) { return BankAlert(amount: amount, store: tidy(found[0])) }
        if let found = match(money + #"\s+(?:was added|has been added|was deposited|has been deposited)"#), let amount = value(found[0]) { return BankAlert(amount: amount, store: "Money added", isIncoming: true) }
        // KOHO deposits, Instant Pay, Cashback & KOHO Cover additions:
        // "Your KOHO account received $120.00 Instant Pay deposit.", "You earned $2.15 Cashback from KOHO.", "KOHO Cover added $50.00 to your Spendable."
        if let found = match(#"(?:received|deposited|added|earned)\s+"# + money), let amount = value(found[0]) {
            let storeLabel: String
            if lower.contains("cashback") {
                storeLabel = "KOHO Cashback"
            } else if lower.contains("cover") {
                storeLabel = "KOHO Cover"
            } else if lower.contains("instant pay") || lower.contains("deposit") {
                storeLabel = lower.contains("koho") ? "KOHO Deposit" : "Direct Deposit"
            } else {
                storeLabel = lower.contains("koho") ? "KOHO Credit" : "Money added"
            }
            return BankAlert(amount: amount, store: storeLabel, isIncoming: true)
        }

        // Multi-line Apple Wallet push notifications, e.g.:
        // "KOHO Financial Inc.\nMcDonald's, Mississauga, ON\n$0.63"
        let lines = normalizedNewlines
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if lines.count >= 2, let lastLine = lines.last,
           let amountMatch = lastLine.range(of: #"^\$\s?([0-9][0-9,]*\.[0-9]{2})$"#, options: .regularExpression) {
            let numeric = String(lastLine[amountMatch]).replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
            let issuerHints = ["koho", "scotiabank", "scotia", "rbc", "td ", "bmo", "cibc", "amex", "visa", "mastercard", "wealthsimple", "apple cash", "tangerine", "simplii", "wallet", "financial"]
            let headerLower = lines[0].lowercased()
            if issuerHints.contains(where: headerLower.contains), let amount = value(numeric) {
                let merchantLine = lines.count >= 3 ? lines[1] : lines[0]
                let merchantOnly = merchantLine.split(separator: ",").first.map(String.init) ?? merchantLine
                return BankAlert(amount: amount, store: tidy(merchantOnly))
            }
        }
        return nil
    }

    /// "MCDONALD'S #1234" reads better as "McDonald's".
    static func tidy(_ name: String) -> String {
        var text = name.replacingOccurrences(of: #"\s*#?\d{3,}.*$"#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .*-"))
        if text.lowercased().hasPrefix("apple.com") { return "Apple" }
        if text.isEmpty { return "Purchase" }
        if text == text.uppercased() {
            text = text.lowercased().split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
            if text.hasPrefix("Mcd") { text = "McD" + text.dropFirst(3) }
        }
        return text
    }
}

/// For Shortcuts → Automation → Email or Message, when Interac or the bank writes about an e-Transfer.
struct LogETransferIntent: AppIntent {
    static var title: LocalizedStringResource = "Log e-Transfer"
    static var description = IntentDescription("Reads an Interac e-Transfer email or text and logs the amount and person.")

    @Parameter(title: "Message") var message: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log the e-Transfer in \(\.$message)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let transfer = ETransferMessage.parse(message) else { throw AutomaticLoggingError.notATransfer }
        await logAutomatically(transfer.pendingAction)
        return .result()
    }
}

/// An e-Transfer read from an Interac or bank message.
struct ETransferMessage: Equatable, Sendable {
    var amount: Double
    var person: String
    var isIncoming: Bool
    var reference: String?

    var pendingAction: WidgetPendingAction {
        WidgetPendingAction(
            kind: .logTransaction,
            title: isIncoming ? "e-Transfer from \(person)" : "e-Transfer to \(person)",
            amount: amount,
            isIncome: isIncoming,
            notes: "Logged from an e-Transfer message",
            paymentMethod: PaymentMethod.eTransfer.rawValue,
            reference: reference,
            person: person
        )
    }

    static func parse(_ text: String) -> ETransferMessage? {
        let clean = text
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{2019}", with: "'")
        let lower = clean.lowercased()
        guard ["e-transfer", "etransfer", "interac", "money transfer"].contains(where: lower.contains) else { return nil }
        // Money that didn't move, or hasn't yet.
        let unfinished = [
            "requested money", "has requested", "is requesting", "money request", "request for money", "request money from",
            "has expired", "transfer expired", "cancelled", "canceled", "was declined", "declined your", "unsuccessful", "failed", "couldn't be"
        ]
        guard !unfinished.contains(where: lower.contains) else { return nil }
        guard let amountText = first(#"\$\s?([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#, in: clean),
              let amount = Double(amountText.replacingOccurrences(of: ",", with: "")), amount > 0 else { return nil }

        let name = #"(\p{L}[\p{L}\p{M}\p{N}'\-. ]{0,48}?)(?=\s+(?:for|was|has|have|and|in|on|with|of|sent|is|using|by)\b|\s*[($,:;!\n\r]|\.(?:\s|$)|\s*$)"#
        let outgoing = [
            #"\byou(?:'ve| have)?(?: just)? sent [^\n]{0,40}?\bto "# + name,
            #"\btransfer (?:[^\n]{0,40}? )?to "# + name,
            #"\bsent to[:\s]+(\p{L}[\p{L}\p{M}\p{N}'\-. ]{0,48}?)(?=\s*(?:\n|$))"#
        ]
        let incoming = [
            #"\breceived [^\n]{0,80}?\bfrom "# + name,
            #"\bdeposit(?:ed)? [^\n]{0,80}?\bfrom "# + name,
            #"\btransfer (?:[^\n]{0,40}? )?from "# + name,
            #"\bsent from[:\s]+(\p{L}[\p{L}\p{M}\p{N}'\-. ]{0,48}?)(?=\s*(?:\n|$))"#,
            #"(?:^|[.!,:\n]\s*)(\p{L}[\p{L}\p{M}\p{N}'\-. ]{0,48}?) (?:has |just )*sent you\b"#
        ]
        let reference = first(#"\breference(?: number| no\.?| #)?\s*[:#]?\s*([A-Z0-9]*[0-9][A-Z0-9]{5,})"#, in: clean)

        func person(_ patterns: [String]) -> String? {
            patterns.lazy.compactMap { first($0, in: clean) }.map(tidy).first { !$0.isEmpty && $0.lowercased() != "you" && !$0.lowercased().hasPrefix("your ") }
        }
        if let from = person(incoming) {
            return ETransferMessage(amount: amount, person: from, isIncoming: true, reference: reference)
        }
        if let to = person(outgoing) {
            return ETransferMessage(amount: amount, person: to, isIncoming: false, reference: reference)
        }
        // Unnamed Scotiabank / bank alert when a completed transfer moved without a recipient name,
        // e.g. "An Interac e-Transfer for $65.00 was sent using account *****06*3883 at 9:58 am ET."
        if lower.contains("was sent") || lower.contains("you sent") || lower.contains("transfer sent") {
            let maskSuffix = first(#"account\s+[*x\d]*(\d{4})"#, in: clean)
            let label = maskSuffix.map { "Account ••\($0)" } ?? "Interac Recipient"
            return ETransferMessage(amount: amount, person: label, isIncoming: false, reference: reference)
        }
        return nil
    }

    /// "JOHN DOE" → "John Doe". Mixed-case names are left as they are.
    nonisolated private static func tidy(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return trimmed == trimmed.uppercased() ? trimmed.capitalized : trimmed
    }

    nonisolated private static func first(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}
