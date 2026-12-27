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

        let name = #"(\p{L}[\p{L}\p{M}'\-. ]{0,48}?)(?=\s+(?:for|was|has|have|and|in|on|with|of|sent|is|using)\b|\s*[($,:;!\n\r]|\.(?:\s|$)|\s*$)"#
        let outgoing = [
            #"\byou(?:'ve| have)?(?: just)? sent [^\n]{0,40}?\bto "# + name,
            #"\btransfer (?:[^\n]{0,40}? )?to "# + name
        ]
        let incoming = [
            #"\breceived [^\n]{0,80}?\bfrom "# + name,
            #"\bdeposit(?:ed)? [^\n]{0,80}?\bfrom "# + name,
            #"\btransfer (?:[^\n]{0,40}? )?from "# + name,
            #"(?:^|[.!,:\n]\s*)(\p{L}[\p{L}\p{M}'\-. ]{0,48}?) (?:has |just )*sent you\b"#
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
