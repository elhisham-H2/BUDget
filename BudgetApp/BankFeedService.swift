import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

struct BankDirectoryPreset: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let region: String
    let defaultCurrency: String
    let defaultProvider: BankConnectionProvider
    let accentHex: String
    let swiftOrRoutingHint: String

    static let presets: [BankDirectoryPreset] = [
        // Oman & GCC
        BankDirectoryPreset(name: "Bank Muscat", region: "Oman", defaultCurrency: "OMR", defaultProvider: .omanOpenBanking, accentHex: "DC2626", swiftOrRoutingHint: "BMUSOMRX"),
        BankDirectoryPreset(name: "National Bank of Oman (NBO)", region: "Oman", defaultCurrency: "OMR", defaultProvider: .omanOpenBanking, accentHex: "7C3AED", swiftOrRoutingHint: "NBOMOMRX"),
        BankDirectoryPreset(name: "Sohar International", region: "Oman", defaultCurrency: "OMR", defaultProvider: .omanOpenBanking, accentHex: "2563EB", swiftOrRoutingHint: "BSHROMRU"),
        BankDirectoryPreset(name: "BankDhofar", region: "Oman", defaultCurrency: "OMR", defaultProvider: .omanOpenBanking, accentHex: "059669", swiftOrRoutingHint: "BDOFOMRX"),
        // Canada
        BankDirectoryPreset(name: "RBC Royal Bank", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "1D4ED8", swiftOrRoutingHint: "ROYCCAT2"),
        BankDirectoryPreset(name: "TD Canada Trust", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "16A34A", swiftOrRoutingHint: "TDOMCATT"),
        BankDirectoryPreset(name: "Scotiabank", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "E11D48", swiftOrRoutingHint: "NOSCCATT"),
        BankDirectoryPreset(name: "BMO Bank of Montreal", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "0284C7", swiftOrRoutingHint: "BOFMCAM2"),
        BankDirectoryPreset(name: "Wealthsimple Cash", region: "Canada", defaultCurrency: "CAD", defaultProvider: .openBanking, accentHex: "9333EA", swiftOrRoutingHint: "WSCACATT"),
        BankDirectoryPreset(name: "KOHO", region: "Canada", defaultCurrency: "CAD", defaultProvider: .openBanking, accentHex: "2B2BFF", swiftOrRoutingHint: "KOHO"),
        BankDirectoryPreset(name: "CIBC", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "B91C1C", swiftOrRoutingHint: "CIBCCATT"),
        BankDirectoryPreset(name: "Tangerine", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "F97316", swiftOrRoutingHint: "TANGERINE"),
        BankDirectoryPreset(name: "Simplii Financial", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "DB2777", swiftOrRoutingHint: "SIMPLII"),
        BankDirectoryPreset(name: "National Bank", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "DC2626", swiftOrRoutingHint: "BNDCCAMM"),
        BankDirectoryPreset(name: "Desjardins", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "15803D", swiftOrRoutingHint: "CCDQCAMM"),
        BankDirectoryPreset(name: "EQ Bank", region: "Canada", defaultCurrency: "CAD", defaultProvider: .openBanking, accentHex: "7C3AED", swiftOrRoutingHint: "EQBANK"),
        BankDirectoryPreset(name: "Neo Financial", region: "Canada", defaultCurrency: "CAD", defaultProvider: .openBanking, accentHex: "111827", swiftOrRoutingHint: "NEO"),
        BankDirectoryPreset(name: "PC Financial", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "DC2626", swiftOrRoutingHint: "PCFIN"),
        BankDirectoryPreset(name: "Rogers Bank", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "E11D48", swiftOrRoutingHint: "ROGERS"),
        BankDirectoryPreset(name: "ATB Financial", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "0284C7", swiftOrRoutingHint: "ATBFCATT"),
        BankDirectoryPreset(name: "Meridian Credit Union", region: "Canada", defaultCurrency: "CAD", defaultProvider: .flinksCanada, accentHex: "0EA5E9", swiftOrRoutingHint: "MERIDIAN"),
        // US & Global
        BankDirectoryPreset(name: "Chase", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "2563EB", swiftOrRoutingHint: "CHASUS33"),
        BankDirectoryPreset(name: "Bank of America", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "DC2626", swiftOrRoutingHint: "BOFAUS3N"),
        BankDirectoryPreset(name: "Wells Fargo", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "B91C1C", swiftOrRoutingHint: "WFBIUS6S"),
        BankDirectoryPreset(name: "Citibank", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "0284C7", swiftOrRoutingHint: "CITIUS33"),
        BankDirectoryPreset(name: "Capital One", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "1D4ED8", swiftOrRoutingHint: "NFBKUS33"),
        BankDirectoryPreset(name: "U.S. Bank", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "1E3A8A", swiftOrRoutingHint: "USBKUS44"),
        BankDirectoryPreset(name: "PNC Bank", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "EA580C", swiftOrRoutingHint: "PNCCUS33"),
        BankDirectoryPreset(name: "Truist Bank", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "6D28D9", swiftOrRoutingHint: "BRBTUS33"),
        BankDirectoryPreset(name: "SoFi", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "0891B2", swiftOrRoutingHint: "SOFIUS"),
        BankDirectoryPreset(name: "Chime", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "16A34A", swiftOrRoutingHint: "CHIME"),
        BankDirectoryPreset(name: "Discover Bank", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "F97316", swiftOrRoutingHint: "DISCUS33"),
        BankDirectoryPreset(name: "Ally Bank", region: "United States", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "7C3AED", swiftOrRoutingHint: "ALLYUS31"),
        BankDirectoryPreset(name: "American Express", region: "Global", defaultCurrency: "USD", defaultProvider: .openBanking, accentHex: "0EA5E9", swiftOrRoutingHint: "AMEX"),
        BankDirectoryPreset(name: "Custom Bank / API", region: "Worldwide", defaultCurrency: "USD", defaultProvider: .customAPI, accentHex: "7C3AED", swiftOrRoutingHint: "CUSTOM")
    ]
}

struct ParsedBankBatch: Sendable {
    var transactions: [AppTransaction]
    var reportedBalance: Double?
    var summaryMessage: String
    /// Set when the feed couldn't be used; the batch is then empty and must not touch the ledger.
    var failureReason: String? = nil

    static func failure(_ reason: String) -> ParsedBankBatch {
        ParsedBankBatch(transactions: [], reportedBalance: nil, summaryMessage: reason, failureReason: reason)
    }
}

enum BankFeedService {

    // MARK: - Live Endpoint Feed

    /// A feed URL is usable only when it is an absolute http(s) URL with a host.
    static func isValidFeedURL(_ raw: String?) -> Bool {
        validatedFeedURL(raw) != nil
    }

    static func validatedFeedURL(_ raw: String?) -> URL? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    /// Pulls transactions from the connection's feed URL. Never invents data: when there is no
    /// usable URL or the request fails, the batch is empty and `failureReason` explains why.
    static func syncConnection(
        _ connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?,
        fetcher: (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }
    ) async -> ParsedBankBatch {
        let raw = connection.endpointURLString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty else {
            return .failure("\(connection.institutionName) has no feed URL, so nothing was synced. Add a feed URL to this connection, or import a CSV, OFX or QFX statement instead.")
        }
        guard let url = validatedFeedURL(raw) else {
            return .failure("The feed URL for \(connection.institutionName) isn't a valid http(s) address, so nothing was synced.")
        }
        return await fetchRemoteWebhookFeed(
            url: url,
            connection: connection,
            categories: categories,
            categoryResolver: categoryResolver,
            fetcher: fetcher
        )
    }

    private struct RemoteBankTransactionDTO: Decodable {
        let id: String?
        let referenceId: String?
        let title: String?
        let merchant: String?
        let descriptor: String?
        let amount: Double
        let type: String?
        let date: String?
        let status: String?
        let mcc: String?
        let runningBalance: Double?
        let location: String?
    }

    private struct RemoteBankEnvelopeDTO: Decodable {
        let balance: Double?
        let currentBalance: Double?
        let transactions: [RemoteBankTransactionDTO]
    }

    private static func fetchRemoteWebhookFeed(
        url: URL,
        connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?,
        fetcher: (URLRequest) async throws -> (Data, URLResponse)
    ) async -> ParsedBankBatch {
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            let (data, response) = try await fetcher(request)
            guard let http = response as? HTTPURLResponse else {
                return .failure("\(connection.institutionName) feed didn't return an HTTP response, so nothing was synced.")
            }
            guard (200...299).contains(http.statusCode) else {
                return .failure("\(connection.institutionName) feed returned HTTP \(http.statusCode), so nothing was synced.")
            }

            let decoder = JSONDecoder()
            let dtos: [RemoteBankTransactionDTO]
            let balance: Double?
            if let envelope = try? decoder.decode(RemoteBankEnvelopeDTO.self, from: data) {
                dtos = envelope.transactions
                balance = envelope.balance ?? envelope.currentBalance
            } else if let directArray = try? decoder.decode([RemoteBankTransactionDTO].self, from: data) {
                dtos = directArray
                balance = nil
            } else {
                return .failure("\(connection.institutionName) feed response wasn't in a recognised JSON format, so nothing was synced.")
            }

            let mapped = dtos.compactMap { dto -> AppTransaction? in
                let absAmount = abs(dto.amount)
                guard absAmount > 0 else { return nil }
                let cleanTitle = (dto.merchant ?? dto.title ?? dto.descriptor ?? "Bank Transaction").trimmingCharacters(in: .whitespacesAndNewlines)
                let isIncome = (dto.type?.lowercased() == "income" || dto.type?.lowercased() == "credit") || (dto.type == nil && dto.amount > 0 && dto.descriptor?.localizedCaseInsensitiveContains("DEPOSIT") == true)
                let cat = categoryResolver(cleanTitle) ?? categories.first
                let parsedDate = dto.date.flatMap(parseFlexibleDate) ?? Date()

                return AppTransaction(
                    title: cleanTitle,
                    amount: absAmount,
                    type: isIncome ? .income : .expense,
                    categoryId: cat?.id ?? UUID(),
                    date: parsedDate,
                    locationName: dto.location,
                    notes: "\(connection.institutionName) ••\(connection.accountMask)",
                    isRecurring: false,
                    paymentMethod: .eTransfer,
                    cardId: connection.linkedCardId,
                    sourceChannel: .bankFeed,
                    bankConnectionId: connection.id,
                    institutionName: connection.institutionName,
                    statementDescriptor: dto.descriptor ?? cleanTitle.uppercased(),
                    merchantCategoryCode: dto.mcc ?? inferMCC(for: cleanTitle, isIncome: isIncome),
                    bankReferenceId: dto.referenceId ?? dto.id ?? "\(connection.accountMask)-\(Int(parsedDate.timeIntervalSince1970))-\(Int((absAmount * 1000).rounded()))",
                    clearingStatus: dto.status ?? "Posted",
                    runningAccountBalance: dto.runningBalance
                )
            }
            return ParsedBankBatch(
                transactions: mapped,
                reportedBalance: balance,
                summaryMessage: "Fetched \(mapped.count) enriched entries from \(connection.institutionName) endpoint."
            )
        } catch {
            return .failure("Couldn't reach the \(connection.institutionName) feed (\(error.localizedDescription)), so nothing was synced.")
        }
    }

    // MARK: - Real CSV / OFX / QFX Bank Statement Parser

    static func parseStatementData(
        _ rawText: String,
        fileExtension: String = "csv",
        connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?
    ) -> ParsedBankBatch {
        let lowerExt = fileExtension.lowercased()
        if lowerExt == "ofx" || lowerExt == "qfx" || lowerExt == "qbo" || rawText.contains("<STMTTRN>") {
            return parseOFXStatement(rawText, connection: connection, categories: categories, categoryResolver: categoryResolver)
        }
        return parseCSVStatement(rawText, connection: connection, categories: categories, categoryResolver: categoryResolver)
    }

    static func parseCSVStatement(
        _ csvText: String,
        connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?
    ) -> ParsedBankBatch {
        let lines = csvText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard lines.count >= 2 else {
            return ParsedBankBatch(transactions: [], reportedBalance: nil, summaryMessage: "CSV file had fewer than 2 lines.")
        }

        let headers = parseCSVRow(lines[0]).map { $0.lowercased() }

        func columnIndex(_ candidates: [String]) -> Int? {
            for candidate in candidates {
                if let exact = headers.firstIndex(where: { $0 == candidate }) { return exact }
            }
            for candidate in candidates {
                if let partial = headers.firstIndex(where: { $0.contains(candidate) }) { return partial }
            }
            return nil
        }

        let dateIdx = columnIndex(["date", "posted", "posting date", "transaction date"])
        let descIdx = columnIndex(["description", "merchant", "title", "payee", "name", "details", "narrative"])
        let memoIdx = columnIndex(["memo", "statement", "descriptor", "notes"])
        let amountIdx = columnIndex(["amount", "value", "cad", "usd", "omr"])
        let debitIdx = columnIndex(["debit", "withdrawal", "outflow", "spent"])
        let creditIdx = columnIndex(["credit", "deposit", "inflow"])
        let balanceIdx = columnIndex(["balance", "running balance"])
        let statusIdx = columnIndex(["status", "state"])
        let mccIdx = columnIndex(["mcc", "category code", "category"])
        let refIdx = columnIndex(["reference", "ref", "id", "fitid", "transaction id"])

        var parsed: [AppTransaction] = []
        var latestBalance: Double? = nil

        for (rowOffset, line) in lines.dropFirst().enumerated() {
            let cols = parseCSVRow(line)
            guard !cols.isEmpty else { continue }

            func cell(_ idx: Int?) -> String? {
                guard let idx, idx >= 0, idx < cols.count else { return nil }
                let val = cols[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                return val.isEmpty ? nil : val
            }

            let rawDesc = cell(descIdx) ?? cell(memoIdx) ?? "Bank Entry #\(rowOffset + 1)"
            let rawMemo = cell(memoIdx) ?? rawDesc
            let date = cell(dateIdx).flatMap(parseFlexibleDate) ?? Date()

            var resolvedAmount: Double = 0
            var isIncome = false

            if let amtStr = cell(amountIdx), let signed = parseNumericAmount(amtStr) {
                resolvedAmount = abs(signed)
                isIncome = signed > 0
            } else if let debStr = cell(debitIdx), let deb = parseNumericAmount(debStr), abs(deb) > 0 {
                resolvedAmount = abs(deb)
                isIncome = false
            } else if let credStr = cell(creditIdx), let cred = parseNumericAmount(credStr), abs(cred) > 0 {
                resolvedAmount = abs(cred)
                isIncome = true
            }

            guard resolvedAmount > 0 else { continue }

            let runningBal = cell(balanceIdx).flatMap(parseNumericAmount)
            if latestBalance == nil, let runningBal {
                latestBalance = runningBal
            }

            let status = cell(statusIdx) ?? "Posted"
            let cleanTitle = prettifyMerchantTitle(rawDesc)
            let mcc = cell(mccIdx) ?? inferMCC(for: cleanTitle, isIncome: isIncome)
            let ref = cell(refIdx) ?? "\(connection.accountMask)-CSV-\(Int(date.timeIntervalSince1970))-\(Int((resolvedAmount * 1000).rounded()))-\(rowOffset)"
            let cat = categoryResolver(cleanTitle) ?? categories.first

            let tx = AppTransaction(
                title: cleanTitle,
                amount: resolvedAmount,
                type: isIncome ? .income : .expense,
                categoryId: cat?.id ?? UUID(),
                date: date,
                notes: "\(connection.institutionName) Statement • \(status)",
                isRecurring: false,
                paymentMethod: .eTransfer,
                cardId: connection.linkedCardId,
                sourceChannel: .statementImport,
                bankConnectionId: connection.id,
                institutionName: connection.institutionName,
                statementDescriptor: rawMemo,
                merchantCategoryCode: mcc,
                bankReferenceId: ref,
                clearingStatus: status,
                runningAccountBalance: runningBal
            )
            parsed.append(tx)
        }

        return ParsedBankBatch(
            transactions: parsed,
            reportedBalance: latestBalance,
            summaryMessage: "Imported \(parsed.count) statement rows from CSV for \(connection.institutionName)."
        )
    }

    static func parseOFXStatement(
        _ ofxText: String,
        connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?
    ) -> ParsedBankBatch {
        let blocks = ofxText.components(separatedBy: "<STMTTRN>")
        var parsed: [AppTransaction] = []

        func tagValue(_ tag: String, in block: String) -> String? {
            guard let startRange = block.range(of: "<\(tag)>", options: .caseInsensitive) else { return nil }
            let rest = String(block[startRange.upperBound...])
            let endIdx = rest.firstIndex(where: { $0 == "<" || $0 == "\n" || $0 == "\r" }) ?? rest.endIndex
            let val = String(rest[..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            return val.isEmpty ? nil : val
        }

        let ledgerBalance = tagValue("BALAMT", in: ofxText).flatMap(parseNumericAmount)

        for (index, block) in blocks.dropFirst().enumerated() {
            guard let amtStr = tagValue("TRNAMT", in: block),
                  let signedAmt = parseNumericAmount(amtStr),
                  abs(signedAmt) > 0 else { continue }

            let name = tagValue("NAME", in: block) ?? "Bank Transaction"
            let memo = tagValue("MEMO", in: block) ?? name
            let trnType = (tagValue("TRNTYPE", in: block) ?? "").uppercased()
            let fitId = tagValue("FITID", in: block) ?? "OFX-\(connection.accountMask)-\(index)-\(Int((abs(signedAmt) * 1000).rounded()))"
            let dtPosted = tagValue("DTPOSTED", in: block).flatMap(parseOFXDate) ?? Date()

            let isIncome = signedAmt > 0 || trnType == "CREDIT" || trnType == "DEP" || trnType == "DIRECTDEP"
            let cleanTitle = prettifyMerchantTitle(name)
            let cat = categoryResolver(cleanTitle) ?? categories.first

            let tx = AppTransaction(
                title: cleanTitle,
                amount: abs(signedAmt),
                type: isIncome ? .income : .expense,
                categoryId: cat?.id ?? UUID(),
                date: dtPosted,
                notes: "\(connection.institutionName) OFX • Posted",
                isRecurring: trnType == "REPEATPMT" || trnType == "DIRECTDEBIT",
                paymentMethod: .eTransfer,
                cardId: connection.linkedCardId,
                sourceChannel: .statementImport,
                bankConnectionId: connection.id,
                institutionName: connection.institutionName,
                statementDescriptor: memo,
                merchantCategoryCode: inferMCC(for: cleanTitle, isIncome: isIncome),
                bankReferenceId: fitId,
                clearingStatus: "Posted",
                runningAccountBalance: nil
            )
            parsed.append(tx)
        }

        return ParsedBankBatch(
            transactions: parsed,
            reportedBalance: ledgerBalance,
            summaryMessage: "Imported \(parsed.count) OFX/QFX records for \(connection.institutionName)."
        )
    }

    // MARK: - PDF Statement Extractor & Parser

    static func extractText(fromPDFData data: Data) -> String? {
        #if canImport(PDFKit)
        guard let document = PDFDocument(data: data), document.pageCount > 0 else { return nil }
        var pages: [String] = []
        for idx in 0..<document.pageCount {
            if let pageString = document.page(at: idx)?.string {
                let cleaned = pageString.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty { pages.append(cleaned) }
            }
        }
        let joined = pages.joined(separator: "\n")
        return joined.isEmpty ? nil : joined
        #else
        return nil
        #endif
    }

    static func parsePDFStatementData(
        _ data: Data,
        connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?
    ) -> ParsedBankBatch {
        guard let extracted = extractText(fromPDFData: data) else {
            return .failure("Couldn't extract selectable text from that PDF statement.")
        }
        return parsePDFStatementText(extracted, connection: connection, categories: categories, categoryResolver: categoryResolver)
    }

    static func parsePDFStatementText(
        _ rawText: String,
        connection: BankConnection,
        categories: [BudgetCategory],
        categoryResolver: (String) -> BudgetCategory?
    ) -> ParsedBankBatch {
        let lines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var reportedBalance: Double? = nil
        var parsed: [AppTransaction] = []
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: Date())

        // Detect statement year hint if present (e.g. "Statement Period: Jan 1, 2026 - Jan 31, 2026")
        var inferredYear = currentYear
        if let yrMatch = rawText.firstMatch(of: #/\b(20[2-3]\d)\b/#), let yr = Int(yrMatch.output.1) {
            inferredYear = yr
        }

        let balanceRegex = try? NSRegularExpression(
            pattern: #"(?:closing|ending|new|statement|current)\s+balance[:\s]*(-?\$?[0-9][0-9,]*\.[0-9]{2})"#,
            options: [.caseInsensitive]
        )
        let dateLeadRegex = try? NSRegularExpression(
            pattern: #"^(\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}(?:,?\s+\d{4})?)\s+(.+)$"#,
            options: [.caseInsensitive]
        )
        let moneyTokenRegex = try? NSRegularExpression(
            pattern: #"([+-]?\s*\$?\s*\(?[0-9][0-9,]*\.[0-9]{2}\)?(?:\s*(?:CR|DR))?)"#,
            options: [.caseInsensitive]
        )

        for (index, line) in lines.enumerated() {
            let fullRange = NSRange(line.startIndex..., in: line)
            if reportedBalance == nil,
               let balMatch = balanceRegex?.firstMatch(in: line, range: fullRange),
               let cap = Range(balMatch.range(at: 1), in: line) {
                reportedBalance = parseNumericAmount(String(line[cap]))
            }

            // Skip obvious summary headers
            let upperLine = line.uppercased()
            if upperLine.contains("OPENING BALANCE") || upperLine.contains("CLOSING BALANCE")
                || upperLine.contains("ENDING BALANCE") || upperLine.contains("PREVIOUS BALANCE")
                || upperLine.contains("TOTAL DEPOSITS") || upperLine.contains("TOTAL WITHDRAWALS")
                || upperLine.hasPrefix("DATE ") || upperLine.contains("PAGE ") {
                continue
            }

            guard let leadMatch = dateLeadRegex?.firstMatch(in: line, range: fullRange),
                  let dateRange = Range(leadMatch.range(at: 1), in: line),
                  let restRange = Range(leadMatch.range(at: 2), in: line) else {
                continue
            }

            let dateToken = String(line[dateRange]).trimmingCharacters(in: .whitespaces)
            let restText = String(line[restRange]).trimmingCharacters(in: .whitespaces)
            let parsedDate = parsePDFStatementDate(dateToken, defaultYear: inferredYear) ?? Date()

            let restNSRange = NSRange(restText.startIndex..., in: restText)
            let matches = moneyTokenRegex?.matches(in: restText, range: restNSRange) ?? []
            guard let firstMoneyMatch = matches.first,
                  let amountRange = Range(firstMoneyMatch.range(at: 1), in: restText) else {
                continue
            }

            let rawAmtToken = String(restText[amountRange])
            let tokenUpper = rawAmtToken.uppercased()
            let cleanNumericToken = rawAmtToken
                .replacingOccurrences(of: "CR", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "DR", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "+", with: "")
                .replacingOccurrences(of: " ", with: "")
            guard let signedValue = parseNumericAmount(cleanNumericToken), abs(signedValue) > 0 else {
                continue
            }

            let descRaw = String(restText[..<amountRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !descRaw.isEmpty else { continue }

            var runningBal: Double? = nil
            if matches.count >= 2, let secondRange = Range(matches[1].range(at: 1), in: restText) {
                let balStr = String(restText[secondRange])
                    .replacingOccurrences(of: "CR", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "DR", with: "", options: .caseInsensitive)
                runningBal = parseNumericAmount(balStr)
                if reportedBalance == nil { reportedBalance = runningBal }
            }

            let descUpper = descRaw.uppercased()
            let incomeKeywords = ["DEPOSIT", "PAYROLL", "DIRECT DEP", "TRANSFER CREDIT", "CUST TRF CR", "E-TRANSFER RECEIVED", "ETRANSFER IN", "REFUND", "CASHBACK", "PAYMENT THANK YOU", "PAYMENT RECEIVED"]
            let isExplicitCredit = rawAmtToken.contains("+") || tokenUpper.contains("CR") || incomeKeywords.contains(where: descUpper.contains)
            let isIncome: Bool
            if connection.accountType.isCreditLiability {
                isIncome = isExplicitCredit || signedValue < 0
            } else {
                isIncome = isExplicitCredit || (signedValue > 0 && (descUpper.contains("CREDIT") || descUpper.contains("INFLOW")))
            }

            let absAmount = abs(signedValue)
            let cleanTitle = prettifyMerchantTitle(descRaw)
            let cat = categoryResolver(cleanTitle) ?? categories.first
            let mcc = inferMCC(for: cleanTitle, isIncome: isIncome)
            let ref = "\(connection.accountMask)-PDF-\(Int(parsedDate.timeIntervalSince1970))-\(Int((absAmount * 1000).rounded()))-\(index)"

            parsed.append(
                AppTransaction(
                    title: cleanTitle,
                    amount: absAmount,
                    type: isIncome ? .income : .expense,
                    categoryId: cat?.id ?? UUID(),
                    date: parsedDate,
                    notes: "\(connection.institutionName) PDF Statement • Posted",
                    isRecurring: false,
                    paymentMethod: .eTransfer,
                    cardId: connection.linkedCardId,
                    sourceChannel: .statementImport,
                    bankConnectionId: connection.id,
                    institutionName: connection.institutionName,
                    statementDescriptor: descRaw,
                    merchantCategoryCode: mcc,
                    bankReferenceId: ref,
                    clearingStatus: "Posted",
                    runningAccountBalance: runningBal
                )
            )
        }

        return ParsedBankBatch(
            transactions: parsed,
            reportedBalance: reportedBalance,
            summaryMessage: parsed.isEmpty
                ? "No transaction lines matched in PDF statement."
                : "Imported \(parsed.count) PDF statement rows for \(connection.institutionName)."
        )
    }

    nonisolated private static func parsePDFStatementDate(_ raw: String, defaultYear: Int) -> Date? {
        if let direct = parseFlexibleDate(raw) { return direct }
        let cleaned = raw.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["MMM d yyyy", "MMMM d yyyy", "MM/dd/yy", "dd/MM/yy"] {
            formatter.dateFormat = fmt
            if fmt.contains("yyyy") {
                if let d = formatter.date(from: "\(cleaned) \(defaultYear)") { return d }
            } else if let d = formatter.date(from: cleaned) {
                return d
            }
        }
        return nil
    }

    // MARK: - Helpers

    nonisolated private static func parseCSVRow(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 1
                } else {
                    inQuotes.toggle()
                }
            } else if c == "," && !inQuotes {
                result.append(current)
                current = ""
            } else {
                current.append(c)
            }
            i += 1
        }
        result.append(current)
        return result
    }

    nonisolated private static func parseNumericAmount(_ raw: String) -> Double? {
        let stripped = raw
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "CA", with: "")
            .replacingOccurrences(of: "US", with: "")
            .replacingOccurrences(of: "OMR", with: "")
            .replacingOccurrences(of: "﷼", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if stripped.hasPrefix("(") && stripped.hasSuffix(")") {
            let inner = String(stripped.dropFirst().dropLast())
            return Double(inner).map { -abs($0) }
        }
        return Double(stripped)
    }

    nonisolated private static func parseFlexibleDate(_ raw: String) -> Date? {
        let formats = ["yyyy-MM-dd", "MM/dd/yyyy", "dd/MM/yyyy", "yyyy/MM/dd", "MMM d, yyyy", "yyyy-MM-dd'T'HH:mm:ssZ"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
            if let date = formatter.date(from: raw) {
                return date
            }
        }
        return ISO8601DateFormatter().date(from: raw)
    }

    nonisolated private static func parseOFXDate(_ raw: String) -> Date? {
        let digits = String(raw.prefix(8))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return formatter.date(from: digits)
    }

    nonisolated private static func prettifyMerchantTitle(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "POS PURCHASE", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "POS DEB", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "VISA DEBIT", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? raw : cleaned.capitalized
    }

    nonisolated private static func inferMCC(for title: String, isIncome: Bool) -> String {
        if isIncome { return "8999 • Direct Deposit / Transfer" }
        let lower = title.lowercased()
        if lower.contains("tim horton") || lower.contains("starbucks") || lower.contains("coffee") || lower.contains("cafe") {
            return "5814 • Coffee & Quick Service"
        }
        if lower.contains("loblaws") || lower.contains("lulu") || lower.contains("walmart") || lower.contains("grocery") || lower.contains("costco") {
            return "5411 • Supermarkets & Grocery"
        }
        if lower.contains("fuel") || lower.contains("shell") || lower.contains("esso") || lower.contains("oomco") || lower.contains("omanoil") {
            return "5541 • Fuel & Service Stations"
        }
        if lower.contains("hydro") || lower.contains("omantel") || lower.contains("rogers") || lower.contains("ooredoo") || lower.contains("utility") {
            return "4900 • Utilities & Telecom"
        }
        return "5999 • Retail & General"
    }
}
