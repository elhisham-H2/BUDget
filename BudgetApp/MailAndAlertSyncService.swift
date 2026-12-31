import SwiftUI
import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Unified Mail, Push & Bank Digest Sync Engine

nonisolated enum MailSyncCandidateKind: String, CaseIterable, Codable, Sendable {
    case transaction = "Transaction"
    case eTransfer = "e-Transfer"
    case balanceSync = "Balance Sync"
    case declinedAlert = "Declined"
}

nonisolated struct MailSyncCandidate: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var kind: MailSyncCandidateKind
    var title: String
    var amount: Double
    var isIncome: Bool
    var isSelected: Bool
    var isDuplicate: Bool
    var accountMask: String?
    var institutionHint: String?
    var reference: String?
    var paymentMethodRaw: String
    var notes: String
    var date: Date
    var eTransferPerson: String?

    init(
        id: UUID = UUID(),
        kind: MailSyncCandidateKind,
        title: String,
        amount: Double,
        isIncome: Bool = false,
        isSelected: Bool = true,
        isDuplicate: Bool = false,
        accountMask: String? = nil,
        institutionHint: String? = nil,
        reference: String? = nil,
        paymentMethod: PaymentMethod = .debit,
        notes: String = "Synced from alert",
        date: Date = Date(),
        eTransferPerson: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.amount = amount
        self.isIncome = isIncome
        self.isSelected = isDuplicate || kind == .declinedAlert ? false : isSelected
        self.isDuplicate = isDuplicate
        self.accountMask = accountMask
        self.institutionHint = institutionHint
        self.reference = reference
        self.paymentMethodRaw = paymentMethod.rawValue
        self.notes = notes
        self.date = date
        self.eTransferPerson = eTransferPerson
    }

    var paymentMethod: PaymentMethod {
        PaymentMethod(rawValue: paymentMethodRaw) ?? .debit
    }
}

enum MailAndAlertSyncService {
    static let gmailSearchFilter = "from:(infoalerts@scotiabank.com OR alerts@koho.ca OR notify@payments.interac.ca) OR subject:(\"Interac e-Transfer\" OR \"Account balance\" OR \"The last 5 transactions\" OR \"Transaction made\" OR \"A payment of\")"
    static let shortcutsKeywords = "Interac e-Transfer, Transaction made, Account balance, InfoAlerts, KOHO"

    static func parseBatch(_ rawText: String, existingTransactions: [AppTransaction] = []) -> [MailSyncCandidate] {
        let normalized = rawText
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return [] }

        let existingRefs = Set(existingTransactions.compactMap(\.bankReferenceId))
        var results: [MailSyncCandidate] = []
        var consumedRanges: [Range<String.Index>] = []

        // 1. Scotiabank Account Balance InfoAlerts:
        // "The balance for account *****06*3883 is -$488.14."
        let balancePattern = #"balance for account\s+([*\dxX]+)\s+is\s+(-?\$\s?[0-9,]+\.[0-9]{2}|\$-?[0-9,]+\.[0-9]{2})"#
        for m in matches(balancePattern, in: normalized) {
            if let full = Range(m.range, in: normalized) { consumedRanges.append(full) }
            let rawMask = capture(m, 1, in: normalized)
            let rawAmount = capture(m, 2, in: normalized)
            if let signed = parseSignedMoney(rawAmount) {
                let last4 = last4Digits(of: rawMask)
                results.append(MailSyncCandidate(
                    kind: .balanceSync,
                    title: "Account ••\(last4 ?? "Bank") Balance",
                    amount: signed,
                    isIncome: signed >= 0,
                    accountMask: last4,
                    institutionHint: "Scotiabank",
                    notes: "Synced from Scotia InfoAlerts"
                ))
            }
        }

        // 2. Scotiabank Last-N Transactions Digest (Checking or Credit Card):
        // "The last 5 transactions on account *****06*3883 are:\nWITHDRAWAL $20.00\n..."
        let digestHeaderPattern = #"last\s+\d+\s+transactions\s+on\s+account\s+([*\dxX]+)\s+are:\s*\n"#
        for headerMatch in matches(digestHeaderPattern, in: normalized) {
            let rawMask = capture(headerMatch, 1, in: normalized)
            let last4 = last4Digits(of: rawMask)
            let isCreditCardMask = rawMask.hasPrefix("4537") || rawMask.hasPrefix("5") || rawMask.contains("517")
            guard let afterHeader = Range(headerMatch.range, in: normalized)?.upperBound else { continue }
            let remainder = String(normalized[afterHeader...])
            let lines = remainder.components(separatedBy: .newlines)
            var lineIdx = 0
            for rawLine in lines {
                let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty { break }
                if trimmed.lowercased().hasPrefix("for more") || trimmed.lowercased().hasPrefix("you are receiving") || trimmed.lowercased().hasPrefix("scotiabank") {
                    break
                }
                guard let txMatch = matches(#"^(.+?)\s+(-?\$\s?[0-9,]+\.[0-9]{2}|\$-?[0-9,]+\.[0-9]{2})$"#, in: trimmed).first else {
                    if lineIdx > 0 { break }
                    continue
                }
                lineIdx += 1
                let desc = capture(txMatch, 1, in: trimmed).trimmingCharacters(in: .whitespaces)
                let amtStr = capture(txMatch, 2, in: trimmed)
                guard let signed = parseSignedMoney(amtStr) else { continue }
                let absAmt = abs(signed)
                let upperDesc = desc.uppercased()
                let isCreditOrDeposit: Bool
                let cleanTitle: String
                let method: PaymentMethod

                if upperDesc.contains("PAYMENTFROM") || (isCreditCardMask && signed < 0) {
                    isCreditOrDeposit = true
                    cleanTitle = "Card Payment (\(desc))"
                    method = .debit
                } else if upperDesc.contains("CUST TRF CR") || upperDesc.contains("DEPOSIT") {
                    isCreditOrDeposit = true
                    cleanTitle = "Customer Transfer Credit"
                    method = .eTransfer
                } else if upperDesc.contains("WITHDRAWAL") {
                    isCreditOrDeposit = false
                    cleanTitle = "ATM / Cash Withdrawal"
                    method = .cash
                } else if upperDesc.contains("POS PURCHASE") {
                    isCreditOrDeposit = false
                    cleanTitle = "Debit POS Purchase"
                    method = .debit
                } else {
                    isCreditOrDeposit = signed < 0
                    cleanTitle = tidyMerchant(desc)
                    method = isCreditCardMask ? .card : .debit
                }

                let syntheticRef = "scotia-\(last4 ?? rawMask)-\(lineIdx)-\(upperDesc.prefix(16))-\(String(format: "%.2f", signed))"
                results.append(MailSyncCandidate(
                    kind: .transaction,
                    title: cleanTitle,
                    amount: absAmt,
                    isIncome: isCreditOrDeposit,
                    isDuplicate: existingRefs.contains(syntheticRef),
                    accountMask: last4,
                    institutionHint: "Scotiabank",
                    reference: syntheticRef,
                    paymentMethod: method,
                    notes: "Synced from Scotia \(lineIdx == 1 ? "recent" : "digest") statement"
                ))
            }
        }

        // 3. Scotiabank Card Payment Received:
        // "A payment of $20.00 to your 4537*****517**** account was received on December 24, 2026."
        let paymentPattern = #"A\s+payment\s+of\s+\$\s?([0-9,]+\.[0-9]{2})\s+to\s+your\s+([*\dxX]+)\s+account\s+was\s+received"#
        for m in matches(paymentPattern, in: normalized) {
            let amt = parseSignedMoney("$" + capture(m, 1, in: normalized)) ?? 0
            let rawMask = capture(m, 2, in: normalized)
            let last4 = last4Digits(of: rawMask)
            let ref = "scotia-pay-\(rawMask)-\(String(format: "%.2f", amt))"
            if amt > 0 {
                results.append(MailSyncCandidate(
                    kind: .transaction,
                    title: last4.map { "Credit Card Payment (••\($0))" } ?? "Credit Card Payment",
                    amount: amt,
                    isIncome: false,
                    isDuplicate: existingRefs.contains(ref),
                    accountMask: last4,
                    institutionHint: "Scotiabank",
                    reference: ref,
                    paymentMethod: .debit,
                    notes: "Payment received confirmation"
                ))
            }
        }

        // 4. Chunk remaining notification / email blocks for KOHO, Apple Wallet & Interac:
        let blocks = splitIntoBlocks(normalized)
        for (idx, block) in blocks.enumerated() {
            let lower = block.lowercased()
            // Skip blocks already handled above
            if lower.contains("balance for account") || lower.contains("transactions on account") || lower.contains("account was received") {
                continue
            }

            // Declined transaction notice (flag without spending impact)
            if lower.contains("declined") {
                let amt = firstAmount(in: block) ?? 0
                let merchant = firstCapture(#"from\s+(.+?)\s+for\s+\$"#, in: block).map { tidyMerchant($0) } ?? "Declined Merchant"
                results.append(MailSyncCandidate(
                    kind: .declinedAlert,
                    title: "Declined: \(merchant)",
                    amount: amt,
                    isIncome: false,
                    isSelected: false,
                    accountMask: nil,
                    institutionHint: lower.contains("koho") ? "KOHO" : nil,
                    reference: nil,
                    paymentMethod: .debit,
                    notes: block
                ))
                continue
            }

            // Interac e-Transfer
            if let etransfer = ETransferMessage.parse(block) {
                let isDup = etransfer.reference.map { existingRefs.contains($0) } ?? false
                let mask = firstCapture(#"(?:ending in|account)\s+[*\dxX]*(\d{4})"#, in: block)
                results.append(MailSyncCandidate(
                    kind: .eTransfer,
                    title: etransfer.isIncoming ? "e-Transfer from \(etransfer.person)" : "e-Transfer to \(etransfer.person)",
                    amount: etransfer.amount,
                    isIncome: etransfer.isIncoming,
                    isDuplicate: isDup,
                    accountMask: mask,
                    institutionHint: lower.contains("koho") ? "KOHO" : (lower.contains("scotiabank") ? "Scotiabank" : nil),
                    reference: etransfer.reference ?? "et-\(idx)-\(etransfer.person)-\(String(format: "%.2f", etransfer.amount))",
                    paymentMethod: .eTransfer,
                    notes: "Interac e-Transfer",
                    eTransferPerson: etransfer.person
                ))
                continue
            }

            // KOHO Spendable balance tail: "You have $0.00 left in your Spendable."
            if let spendableText = firstCapture(#"You have\s+(-?\$\s?[0-9,]+\.[0-9]{2})\s+left in your Spendable"#, in: block),
               let spendable = parseSignedMoney(spendableText) {
                results.append(MailSyncCandidate(
                    kind: .balanceSync,
                    title: "KOHO Spendable Balance",
                    amount: spendable,
                    isIncome: spendable >= 0,
                    institutionHint: "KOHO",
                    notes: "Synced from KOHO Spendable alert"
                ))
            }

            // Bank / Apple Wallet Purchase or Deposit
            if let alert = BankAlert.parse(block) {
                let walletHint = lower.contains("koho") ? "KOHO" : (lower.contains("scotia") ? "Scotiabank" : nil)
                let method: PaymentMethod = (block.components(separatedBy: .newlines).count >= 2 && walletHint != nil && !lower.contains("spent")) ? .applePay : (alert.isIncoming ? .eTransfer : .debit)
                let syntheticRef = "alert-\(idx)-\(alert.store)-\(String(format: "%.2f", alert.amount))"
                results.append(MailSyncCandidate(
                    kind: .transaction,
                    title: alert.store,
                    amount: alert.amount,
                    isIncome: alert.isIncoming,
                    isDuplicate: existingRefs.contains(syntheticRef),
                    institutionHint: walletHint,
                    reference: syntheticRef,
                    paymentMethod: method,
                    notes: BankAlert.note
                ))
            }
        }

        // Fallback if entire input is a single KOHO/Apple Wallet block not split above
        if results.isEmpty {
            if let etransfer = ETransferMessage.parse(normalized) {
                let isDup = etransfer.reference.map { existingRefs.contains($0) } ?? false
                results.append(MailSyncCandidate(
                    kind: .eTransfer,
                    title: etransfer.isIncoming ? "e-Transfer from \(etransfer.person)" : "e-Transfer to \(etransfer.person)",
                    amount: etransfer.amount,
                    isIncome: etransfer.isIncoming,
                    isDuplicate: isDup,
                    reference: etransfer.reference,
                    paymentMethod: .eTransfer,
                    notes: "Interac e-Transfer",
                    eTransferPerson: etransfer.person
                ))
            } else if let alert = BankAlert.parse(normalized) {
                results.append(MailSyncCandidate(
                    kind: .transaction,
                    title: alert.store,
                    amount: alert.amount,
                    isIncome: alert.isIncoming,
                    paymentMethod: .debit,
                    notes: BankAlert.note
                ))
            }
        }

        return results
    }

    // MARK: - Helpers

    private static func splitIntoBlocks(_ text: String) -> [String] {
        let doubleNewline = text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if doubleNewline.count > 1 { return doubleNewline }
        return [text]
    }

    private static func parseSignedMoney(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let isNegative = trimmed.hasPrefix("-") || trimmed.contains("$-")
        let numeric = trimmed
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let val = Double(numeric) else { return nil }
        return isNegative ? -val : val
    }

    private static func firstAmount(in text: String) -> Double? {
        guard let raw = firstCapture(#"\$\s?([0-9,]+\.[0-9]{2})"#, in: text) else { return nil }
        return Double(raw.replacingOccurrences(of: ",", with: ""))
    }

    private static func last4Digits(of mask: String) -> String? {
        let digits = mask.filter(\.isNumber)
        guard digits.count >= 4 else { return digits.isEmpty ? nil : digits }
        return String(digits.suffix(4))
    }

    private static func tidyMerchant(_ raw: String) -> String {
        BankAlert.tidy(raw)
    }

    private static func matches(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func capture(_ match: NSTextCheckingResult, _ index: Int, in text: String) -> String {
        guard index < match.numberOfRanges, let range = Range(match.range(at: index), in: text) else { return "" }
        return String(text[range])
    }

    private static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard let m = matches(pattern, in: text).first else { return nil }
        let s = capture(m, 1, in: text).trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
}

// MARK: - Interactive Mail, Gmail & Notification Sync View

struct MailAndAlertSyncView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var store: AppDataStore

    @AppStorage("h2_mail_sync_autoclipboard_v1") private var autoCheckClipboard = false
    @State private var rawInput = ""
    @State private var candidates: [MailSyncCandidate] = []
    @State private var statusBanner: String? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollView {
                    VStack(spacing: 16) {
                        headerCard
                        batchInputCard
                        if !candidates.isEmpty {
                            previewResultsCard
                        }
                        automationSetupCard
                    }
                    .padding()
                }
            }
            .navigationTitle("Mail & Alert Sync")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                if autoCheckClipboard, rawInput.isEmpty {
                    pullClipboardIfLooksRelevant()
                }
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "envelope.badge.shield.half.filled")
                .font(.title2.bold())
                .foregroundStyle(.cyan)
                .frame(width: 48, height: 48)
                .background(Color.cyan.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("KOHO, Scotiabank, Apple Wallet & Interac")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(H2Theme.primaryText)
                Text("Paste bank alerts or emails — or connect Gmail / Apple Mail via iOS Shortcuts so transactions & balances update automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var batchInputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("PASTE EMAIL OR NOTIFICATION")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                #if !os(tvOS)
                PasteButton(payloadType: String.self) { items in
                    if let first = items.first, !first.isEmpty {
                        rawInput = first
                        parseInput()
                    }
                }
                .tint(store.activeAccent.primary)
                #endif
            }

            TextEditor(text: $rawInput)
                .frame(minHeight: 130)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .font(.caption.monospaced())

            HStack(spacing: 10) {
                Button {
                    parseInput()
                } label: {
                    Label("Scan Text", systemImage: "text.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(store.activeAccent.primary)
                .disabled(rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if !rawInput.isEmpty {
                    Button("Clear") {
                        rawInput = ""
                        candidates = []
                        statusBanner = nil
                    }
                    .buttonStyle(.bordered)
                }
            }

            if let statusBanner {
                Text(statusBanner)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var previewResultsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("DETECTED UPDATES (\(candidates.count))")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                let selectedCount = candidates.filter(\.isSelected).count
                Text("\(selectedCount) selected")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            ForEach($candidates) { $item in
                HStack(spacing: 10) {
                    if item.kind != .declinedAlert {
                        Button {
                            item.isSelected.toggle()
                        } label: {
                            Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.isSelected ? store.activeAccent.inkHighlight : .secondary)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.title)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(H2Theme.primaryText)
                            if item.isDuplicate {
                                Text("ALREADY LOGGED")
                                    .font(.system(size: 9, weight: .black, design: .rounded))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.yellow.opacity(0.2))
                                    .foregroundStyle(.yellow)
                                    .clipShape(Capsule())
                            }
                        }
                        Text("\(item.kind.rawValue)\(item.institutionHint.map { " • \($0)" } ?? "")\(item.accountMask.map { " ••\($0)" } ?? "")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text((item.kind == .balanceSync ? item.amount : (item.isIncome ? item.amount : -item.amount)).formattedCurrency(privacyHidden: store.isPrivacyMode, localeIdentifier: store.activeLocaleIdentifier))
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(item.kind == .declinedAlert ? .orange : (item.kind == .balanceSync ? .cyan : (item.isIncome ? .green : H2Theme.primaryText)))
                }
                .padding(10)
                .background(H2Theme.obsidianElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            let applyCount = candidates.filter(\.isSelected).count
            Button {
                applySelected()
            } label: {
                Label("Apply \(applyCount) Selected Update\(applyCount == 1 ? "" : "s")", systemImage: "checkmark.seal.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(applyCount == 0)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var automationSetupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("GMAIL, APPLE MAIL & PUSH AUTO-SYNC")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(store.activeAccent.inkHighlight)

            Toggle("Check clipboard automatically when opening Mail Sync", isOn: $autoCheckClipboard)
                .tint(store.activeAccent.primary)
                .font(.subheadline)

            Text("1. **Gmail Users**: Create a Gmail filter using the query below and choose *Forward it to* your iCloud / Apple Mail address (or read them right here).\n2. **Apple Shortcuts → Automation → + → Email**: Match Subject/Body (`Interac e-Transfer`, `InfoAlerts`, `Account balance`, `Transaction made`), choose **Run Immediately**, and add BUDget's **Log Bank Alert** or **Log e-Transfer** action.\n3. **Bank Push Alerts**: On iPhone, when a KOHO, Scotiabank, or Apple Wallet alert arrives, tap the notification or copy it and open this screen.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    copyText(MailAndAlertSyncService.gmailSearchFilter)
                    statusBanner = "Gmail search filter copied to clipboard."
                } label: {
                    Label("Copy Gmail Filter", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    if let url = URL(string: "shortcuts://") {
                        openURL(url)
                    }
                } label: {
                    Label("Open Shortcuts", systemImage: "bolt.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(store.activeAccent.inkHighlight)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private func parseInput() {
        candidates = MailAndAlertSyncService.parseBatch(rawInput, existingTransactions: store.transactions)
        if candidates.isEmpty {
            statusBanner = "No transactions, e-Transfers, or balance alerts detected in that text."
        } else {
            statusBanner = "Detected \(candidates.count) item(s). Review before applying."
        }
    }

    private func applySelected() {
        var txAdded = 0
        var balancesUpdated = 0
        for item in candidates where item.isSelected {
            switch item.kind {
            case .balanceSync:
                if store.applyParsedBalanceSync(maskLast4: item.accountMask, balance: item.amount, institutionHint: item.institutionHint) {
                    balancesUpdated += 1
                }
            case .eTransfer:
                let action = WidgetPendingAction(
                    kind: .logTransaction,
                    title: item.title,
                    amount: item.amount,
                    isIncome: item.isIncome,
                    notes: item.notes,
                    cardHint: item.accountMask,
                    paymentMethod: PaymentMethod.eTransfer.rawValue,
                    reference: item.reference,
                    person: item.eTransferPerson
                )
                BudgetSharedBridge.enqueueAction(action)
                store.logETransferRecord(ETransferRecord(
                    direction: item.isIncome ? .received : .sent,
                    personName: item.eTransferPerson ?? item.title,
                    amount: item.amount,
                    reason: item.notes,
                    reference: item.reference
                ))
                txAdded += 1
            case .transaction:
                let action = WidgetPendingAction(
                    kind: .logTransaction,
                    title: item.title,
                    amount: item.amount,
                    isIncome: item.isIncome,
                    notes: item.notes,
                    cardHint: item.accountMask,
                    paymentMethod: item.paymentMethodRaw,
                    reference: item.reference
                )
                BudgetSharedBridge.enqueueAction(action)
                txAdded += 1
            case .declinedAlert:
                continue
            }
        }
        store.syncPendingWidgetActions()
        candidates.removeAll()
        rawInput = ""
        statusBanner = "Applied \(txAdded) transaction(s) and synced \(balancesUpdated) account balance(s)."
        H2Haptic.success()
    }

    private func pullClipboardIfLooksRelevant() {
        #if canImport(UIKit) && !os(tvOS)
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        let parsed = MailAndAlertSyncService.parseBatch(text, existingTransactions: store.transactions)
        if !parsed.isEmpty {
            rawInput = text
            candidates = parsed
        }
        #elseif canImport(AppKit)
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        let parsed = MailAndAlertSyncService.parseBatch(text, existingTransactions: store.transactions)
        if !parsed.isEmpty {
            rawInput = text
            candidates = parsed
        }
        #endif
    }

    private func copyText(_ text: String) {
        #if canImport(UIKit) && !os(tvOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
