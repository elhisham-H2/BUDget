import SwiftUI
import Combine
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Pure Mathematical, Programmer, Graphing & Finance Engine

nonisolated enum CalculatorAngleUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case deg = "DEG"
    case rad = "RAD"
    case grad = "GRAD"
    var id: String { rawValue }

    func toRadians(_ value: Double) -> Double {
        switch self {
        case .deg: return value * .pi / 180.0
        case .rad: return value
        case .grad: return value * .pi / 200.0
        }
    }

    func fromRadians(_ radians: Double) -> Double {
        switch self {
        case .deg: return radians * 180.0 / .pi
        case .rad: return radians
        case .grad: return radians * 200.0 / .pi
        }
    }
}

nonisolated enum CalculatorBitWidth: Int, CaseIterable, Identifiable, Sendable {
    case w8 = 8
    case w16 = 16
    case w32 = 32
    case w64 = 64
    var id: Int { rawValue }
    var label: String { "\(rawValue)-bit" }

    var mask: UInt64 {
        switch self {
        case .w8: return 0xFF
        case .w16: return 0xFFFF
        case .w32: return 0xFFFF_FFFF
        case .w64: return UInt64.max
        }
    }

    func formatSigned(_ value: UInt64) -> Int64 {
        let masked = value & mask
        let signBit: UInt64 = 1 << (rawValue - 1)
        if masked & signBit != 0 {
            if self == .w64 { return Int64(bitPattern: masked) }
            return Int64(masked) - Int64(1 << rawValue)
        }
        return Int64(bitPattern: masked)
    }
}

nonisolated enum CalculatorEngine {
    /// Full PEMDAS recursive-descent expression parser with functions, constants (`pi`, `e`), and `x` substitution.
    static func evaluate(_ expression: String, x: Double = 0, angleUnit: CalculatorAngleUnit = .rad) -> Double? {
        let cleaned = expression
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "π", with: "pi")
            .replacingOccurrences(of: "√(", with: "sqrt(")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let tokens = tokenize(cleaned)
        guard !tokens.isEmpty else { return nil }
        var parser = ExprParser(tokens: tokens, x: x, angleUnit: angleUnit)
        guard let result = parser.parseExpression(), parser.isAtEnd, result.isFinite else {
            return nil
        }
        return result
    }

    static func factorial(_ n: Double) -> Double? {
        guard n >= 0, n <= 170, n.rounded() == n else { return nil }
        let intN = Int(n)
        if intN <= 1 { return 1 }
        var acc = 1.0
        for k in 2...intN { acc *= Double(k) }
        return acc
    }

    static func loanMonthlyPayment(principal: Double, annualRatePercent: Double, months: Int) -> Double {
        guard principal > 0, months > 0 else { return 0 }
        let r = (annualRatePercent / 100.0) / 12.0
        if r <= 0 { return principal / Double(months) }
        let factor = pow(1 + r, Double(months))
        return principal * (r * factor) / max(1e-12, factor - 1)
    }

    static func compoundFutureValue(principal: Double, monthlyContribution: Double, annualRatePercent: Double, years: Double, compoundsPerYear: Int = 12) -> Double {
        let n = Double(max(1, compoundsPerYear))
        let r = annualRatePercent / 100.0
        let t = max(0, years)
        if r == 0 {
            return principal + monthlyContribution * 12.0 * t
        }
        let growth = pow(1 + r / n, n * t)
        let fvPrincipal = principal * growth
        let monthlyRate = r / 12.0
        let totalMonths = t * 12.0
        let fvContrib = monthlyContribution * ((pow(1 + monthlyRate, totalMonths) - 1) / monthlyRate)
        return fvPrincipal + fvContrib
    }

    static func formatDisplay(_ value: Double) -> String {
        guard value.isFinite else { return "Error" }
        let cleaned = abs(value) < 1e-12 ? 0 : value
        if abs(cleaned) >= 1e12 || (abs(cleaned) > 0 && abs(cleaned) < 1e-7) {
            return String(format: "%.6g", cleaned)
        }
        if cleaned.rounded() == cleaned && abs(cleaned) < 1e15 {
            return String(format: "%.0f", cleaned)
        }
        let s = String(format: "%.10f", cleaned)
        var trimmed = s
        while trimmed.last == "0" { trimmed.removeLast() }
        if trimmed.last == "." { trimmed.removeLast() }
        return trimmed
    }

    // MARK: Tokenizer & Parser

    private enum Token {
        case number(Double)
        case ident(String)
        case op(Character)
        case lparen
        case rparen
    }

    private static func tokenize(_ input: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }
            if ch.isNumber || ch == "." {
                var numStr = ""
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") {
                    numStr.append(chars[i])
                    i += 1
                }
                if i < chars.count && (chars[i] == "e" || chars[i] == "E") {
                    if i + 1 < chars.count && (chars[i + 1].isNumber || chars[i + 1] == "+" || chars[i + 1] == "-") {
                        numStr.append(chars[i])
                        i += 1
                        if chars[i] == "+" || chars[i] == "-" {
                            numStr.append(chars[i])
                            i += 1
                        }
                        while i < chars.count && chars[i].isNumber {
                            numStr.append(chars[i])
                            i += 1
                        }
                    }
                }
                if let val = Double(numStr) {
                    tokens.append(.number(val))
                } else {
                    return []
                }
                continue
            }
            if ch.isLetter {
                var id = ""
                while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    id.append(chars[i])
                    i += 1
                }
                if case .number(_) = tokens.last {
                    tokens.append(.op("*"))
                } else if case .rparen = tokens.last {
                    tokens.append(.op("*"))
                }
                tokens.append(.ident(id.lowercased()))
                continue
            }
            if ch == "(" {
                if case .number(_) = tokens.last {
                    tokens.append(.op("*"))
                } else if case .rparen = tokens.last {
                    tokens.append(.op("*"))
                }
                tokens.append(.lparen)
                i += 1
                continue
            }
            if ch == ")" {
                tokens.append(.rparen)
                i += 1
                continue
            }
            if "+-*/^%!".contains(ch) {
                tokens.append(.op(ch))
                i += 1
                continue
            }
            return []
        }
        return tokens
    }

    private struct ExprParser {
        let tokens: [Token]
        let x: Double
        let angleUnit: CalculatorAngleUnit
        var pos = 0

        var isAtEnd: Bool { pos >= tokens.count }

        mutating func parseExpression() -> Double? {
            guard var lhs = parseTerm() else { return nil }
            while pos < tokens.count {
                guard case .op(let ch) = tokens[pos], ch == "+" || ch == "-" else { break }
                pos += 1
                guard let rhs = parseTerm() else { return nil }
                lhs = ch == "+" ? (lhs + rhs) : (lhs - rhs)
            }
            return lhs
        }

        mutating func parseTerm() -> Double? {
            guard var lhs = parsePower() else { return nil }
            while pos < tokens.count {
                guard case .op(let ch) = tokens[pos], ch == "*" || ch == "/" || ch == "%" else { break }
                pos += 1
                guard let rhs = parsePower() else { return nil }
                if ch == "*" {
                    lhs *= rhs
                } else if ch == "/" {
                    if rhs == 0 { return nil }
                    lhs /= rhs
                } else {
                    if rhs == 0 { return nil }
                    lhs = lhs.truncatingRemainder(dividingBy: rhs)
                }
            }
            return lhs
        }

        mutating func parsePower() -> Double? {
            guard var base = parseUnary() else { return nil }
            if pos < tokens.count, case .op(let ch) = tokens[pos], ch == "^" {
                pos += 1
                guard let exp = parsePower() else { return nil }
                base = pow(base, exp)
            }
            return base
        }

        mutating func parseUnary() -> Double? {
            if pos < tokens.count, case .op(let ch) = tokens[pos], ch == "+" || ch == "-" {
                pos += 1
                guard let val = parseUnary() else { return nil }
                return ch == "-" ? -val : val
            }
            guard var value = parsePrimary() else { return nil }
            while pos < tokens.count, case .op(let ch) = tokens[pos], ch == "!" || ch == "%" {
                if ch == "!" {
                    pos += 1
                    guard let fact = CalculatorEngine.factorial(value) else { return nil }
                    value = fact
                } else {
                    // Postfix percent when not followed by unary number/term? Handled cleanly: e.g. 50% -> 0.5
                    let nextIsFactor: Bool = {
                        guard pos + 1 < tokens.count else { return false }
                        switch tokens[pos + 1] {
                        case .number, .ident, .lparen: return true
                        default: return false
                        }
                    }()
                    if nextIsFactor { break }
                    pos += 1
                    value /= 100.0
                }
            }
            return value
        }

        mutating func parsePrimary() -> Double? {
            guard pos < tokens.count else { return nil }
            switch tokens[pos] {
            case .number(let val):
                pos += 1
                return val
            case .lparen:
                pos += 1
                guard let inner = parseExpression(), pos < tokens.count, case .rparen = tokens[pos] else { return nil }
                pos += 1
                return inner
            case .ident(let name):
                pos += 1
                if pos < tokens.count, case .lparen = tokens[pos] {
                    pos += 1
                    guard let arg = parseExpression(), pos < tokens.count, case .rparen = tokens[pos] else { return nil }
                    pos += 1
                    return applyFunction(name, arg: arg)
                }
                switch name {
                case "x": return x
                case "pi": return .pi
                case "e": return M_E
                default: return nil
                }
            default:
                return nil
            }
        }

        private func applyFunction(_ name: String, arg: Double) -> Double? {
            switch name {
            case "sin": return sin(angleUnit.toRadians(arg))
            case "cos": return cos(angleUnit.toRadians(arg))
            case "tan": return tan(angleUnit.toRadians(arg))
            case "asin":
                guard abs(arg) <= 1 else { return nil }
                return angleUnit.fromRadians(asin(arg))
            case "acos":
                guard abs(arg) <= 1 else { return nil }
                return angleUnit.fromRadians(acos(arg))
            case "atan":
                return angleUnit.fromRadians(atan(arg))
            case "sinh": return sinh(arg)
            case "cosh": return cosh(arg)
            case "tanh": return tanh(arg)
            case "sqrt": return arg >= 0 ? sqrt(arg) : nil
            case "cbrt": return cbrt(arg)
            case "ln": return arg > 0 ? log(arg) : nil
            case "log", "log10": return arg > 0 ? log10(arg) : nil
            case "log2": return arg > 0 ? log2(arg) : nil
            case "exp": return exp(arg)
            case "abs": return abs(arg)
            case "floor": return floor(arg)
            case "ceil": return ceil(arg)
            default: return nil
            }
        }
    }
}

// MARK: - History Item & Persistence

nonisolated struct CalcTapeEntry: Identifiable, Equatable, Codable, Sendable {
    var id: UUID = UUID()
    var modeLabel: String = "Standard"
    var expression: String
    var result: Double
    var formattedResult: String
    var createdAt: Date = Date()
}

extension CalculatorEngine {
    nonisolated static let historyStorageKey = "h2_calc_history_v1"

    nonisolated static func loadHistory(defaults: UserDefaults = .standard) -> [CalcTapeEntry] {
        guard let data = defaults.data(forKey: historyStorageKey),
              let decoded = try? JSONDecoder().decode([CalcTapeEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    nonisolated static func saveHistory(_ entries: [CalcTapeEntry], defaults: UserDefaults = .standard) {
        let trimmed = Array(entries.prefix(120))
        if let data = try? JSONEncoder().encode(trimmed) {
            defaults.set(data, forKey: historyStorageKey)
        }
    }

    nonisolated static func formatCopyLine(for entry: CalcTapeEntry) -> String {
        "\(entry.expression) = \(entry.formattedResult)"
    }

    nonisolated static func formatCopyAll(entries: [CalcTapeEntry]) -> String {
        entries.map { "[\($0.modeLabel)] \($0.expression) = \($0.formattedResult)" }
            .joined(separator: "\n")
    }
}

// MARK: - Calculator Pro View (6 Modes)

struct CalculatorProView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    enum CalcMode: String, CaseIterable, Identifiable {
        case standard = "Standard"
        case scientific = "Scientific"
        case programmer = "Programmer"
        case graphing = "Graphing"
        case finance = "Finance"
        case unitsFX = "Units & FX"
        var id: String { rawValue }
    }

    @State private var mode: CalcMode = .scientific
    @State private var expression = ""
    @State private var displayResult = "0"
    @State private var tape: [CalcTapeEntry] = CalculatorEngine.loadHistory()
    @State private var memoryValue: Double = 0
    @State private var angleUnit: CalculatorAngleUnit = .deg
    @State private var secondFunctions = false
    @State private var loggedBanner: String?
    @State private var showingHistorySheet = false

    // Programmer state
    @State private var progValue: UInt64 = 42
    @State private var progWidth: CalculatorBitWidth = .w16
    @State private var progSigned = false
    @State private var progPendingOp: String?
    @State private var progStoredOperand: UInt64 = 0

    // Graphing state
    @State private var graphExpr1 = "sin(x)"
    @State private var graphExpr2 = "0.25*x^2 - 1"
    @State private var graphExpr3 = "cos(2*x)"
    @State private var graphScale: Double = 40.0 // pixels per unit
    @State private var graphOffsetX: Double = 0
    @State private var graphOffsetY: Double = 0
    @State private var traceX: Double = 1.0

    // Finance & Unit Converter state
    enum FinanceTool: String, CaseIterable, Identifiable {
        case loan = "Loan EMI"
        case compound = "Compound"
        case tipTax = "Tip & Tax"
        case units = "Units"
        var id: String { rawValue }
    }
    @State private var financeTool: FinanceTool = .loan
    @State private var loanPrincipal = "12000"
    @State private var loanAPR = "9.99"
    @State private var loanMonths = "36"
    @State private var compPrincipal = "5000"
    @State private var compMonthly = "300"
    @State private var compAPR = "7.5"
    @State private var compYears = "10"
    @State private var billSubtotal = "85.00"
    @State private var tipPercent = 15.0
    @State private var taxPercent = 13.0
    @State private var splitPeople = 1
    @State private var unitFXCategory: UnitFXCategory = .currency
    @State private var unitInput = "100"
    @State private var fromUnitIdx = 0
    @State private var toUnitIdx = 1
    @State private var isRefreshingFX = false

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                VStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(CalcMode.allCases) { item in
                                let selected = mode == item
                                Button {
                                    H2Haptic.selection()
                                    mode = item
                                } label: {
                                    Text(store.l(item.rawValue))
                                        .font(.caption.bold())
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal)
                    }

                    if let loggedBanner {
                        Text(loggedBanner)
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.green.opacity(0.16), in: Capsule())
                    }

                    GeometryReader { pageGeo in
                        switch mode {
                        case .standard:
                            standardCalculatorBody(height: pageGeo.size.height)
                        case .scientific:
                            scientificCalculatorBody(height: pageGeo.size.height)
                        case .programmer:
                            programmerCalculatorBody(height: pageGeo.size.height)
                        case .graphing:
                            graphingCalculatorBody(height: pageGeo.size.height)
                        case .finance:
                            financeConverterBody(height: pageGeo.size.height)
                        case .unitsFX:
                            unitsFXBody(height: pageGeo.size.height)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.top, 4)
            }
            .navigationTitle(store.l("Calculator Pro"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        H2Haptic.tap()
                        showingHistorySheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                            if !tape.isEmpty {
                                Text("\(tape.count)")
                                    .font(.caption2.bold().monospacedDigit())
                            }
                        }
                    }
                    .accessibilityLabel(store.l("History"))

                    Button(store.l("Done")) { dismiss() }
                        .fontWeight(.bold)
                }
            }
            .sheet(isPresented: $showingHistorySheet) {
                CalcHistorySheet(
                    entries: $tape,
                    activeAccent: store.activeAccent,
                    onCopyText: { text, feedback in
                        copyCalcText(text, banner: feedback)
                    },
                    onSelectEntry: { entry in
                        expression = entry.expression
                        displayResult = entry.formattedResult
                        if entry.modeLabel == CalcMode.standard.rawValue { mode = .standard }
                        else if entry.modeLabel == CalcMode.scientific.rawValue { mode = .scientific }
                        showingHistorySheet = false
                    },
                    onClearAll: {
                        tape.removeAll()
                        CalculatorEngine.saveHistory(tape)
                    }
                )
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    // MARK: - Display & Tape Header

    private var calcDisplayCard: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if !tape.isEmpty {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tape.prefix(8)) { item in
                                Button {
                                    expression = item.formattedResult
                                    displayResult = item.formattedResult
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("\(item.expression) = \(item.formattedResult)")
                                            .font(.caption2.monospaced())
                                        Image(systemName: "doc.on.doc")
                                            .font(.system(size: 9))
                                            .opacity(0.75)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(H2Theme.obsidianElevated, in: Capsule())
                                    .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        copyCalcText(item.formattedResult, banner: store.l("Copied result"))
                                    } label: {
                                        Label(store.l("Copy Result"), systemImage: "doc.on.doc")
                                    }
                                    Button {
                                        copyCalcText(CalculatorEngine.formatCopyLine(for: item), banner: store.l("Copied equation"))
                                    } label: {
                                        Label(store.l("Copy Equation"), systemImage: "equal.square")
                                    }
                                }
                            }
                        }
                    }

                    Button {
                        copyCalcText(CalculatorEngine.formatCopyAll(entries: tape), banner: "\(store.l("Copied")) \(tape.count)")
                    } label: {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.caption2.bold())
                            .padding(6)
                            .background(store.activeAccent.primary.opacity(0.22), in: Circle())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.l("Copy All History"))

                    Button {
                        showingHistorySheet = true
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.caption2.bold())
                            .padding(6)
                            .background(H2Theme.obsidianElevated, in: Circle())
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.l("History"))
                }
            }

            HStack {
                if memoryValue != 0 {
                    Text("M: \(CalculatorEngine.formatDisplay(memoryValue))")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(store.activeAccent.primary.opacity(0.25), in: Capsule())
                }
                Spacer()
                Text(expression.isEmpty ? " " : expression)
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Button {
                    copyCalcText(displayResult, banner: "\(store.l("Copied")): \(displayResult)")
                } label: {
                    Label(store.l("Copy"), systemImage: "doc.on.doc")
                        .font(.caption2.bold())
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(H2Theme.obsidianElevated, in: Capsule())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)

                if let val = Double(displayResult), val > 0 {
                    Button {
                        let catId = store.categories.first?.id ?? UUID()
                        store.addTransaction(AppTransaction(title: "Calculator Entry", amount: val, type: .expense, categoryId: catId, date: Date(), notes: "From Calculator Pro"))
                        H2Haptic.success()
                        loggedBanner = "Logged \(val.formattedCurrency()) as expense"
                    } label: {
                        Label(store.l("Log Expense"), systemImage: "plus.circle.fill")
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.green.opacity(0.18), in: Capsule())
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(displayResult)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
        .padding(.horizontal)
    }

    // MARK: - 1. Standard Mode (Full Page)

    private func standardCalculatorBody(height: CGFloat) -> some View {
        VStack(spacing: 10) {
            calcDisplayCard

            VStack(spacing: 10) {
                keypadRow([("AC", .utility), ("⌫", .utility), ("%", .utility), ("÷", .op)], expandHeight: true)
                keypadRow([("7", .digit), ("8", .digit), ("9", .digit), ("×", .op)], expandHeight: true)
                keypadRow([("4", .digit), ("5", .digit), ("6", .digit), ("−", .op)], expandHeight: true)
                keypadRow([("1", .digit), ("2", .digit), ("3", .digit), ("+", .op)], expandHeight: true)
                keypadRow([("(", .utility), ("0", .digit), (".", .digit), ("=", .equals)], expandHeight: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal)
            .padding(.bottom, 10)
        }
        .frame(width: nil, height: max(320, height), alignment: .top)
    }

    // MARK: - 2. Scientific Mode (Full Page)

    private func scientificCalculatorBody(height: CGFloat) -> some View {
        Group {
            if height >= 560 {
                scientificStack(expandKeys: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, 10)
            } else {
                ScrollView {
                    scientificStack(expandKeys: false)
                        .padding(.bottom, 16)
                }
            }
        }
    }

    private func scientificStack(expandKeys: Bool) -> some View {
        VStack(spacing: 8) {
            calcDisplayCard

            HStack(spacing: 8) {
                Picker("Angle", selection: $angleUnit) {
                    ForEach(CalculatorAngleUnit.allCases) { u in
                        Text(u.rawValue).tag(u)
                    }
                }
                .pickerStyle(.segmented)

                Button {
                    secondFunctions.toggle()
                    H2Haptic.tap()
                } label: {
                    Text("2nd")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(secondFunctions ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal)

            HStack(spacing: 8) {
                sciMiniButton("MC") { memoryValue = 0 }
                sciMiniButton("MR") { appendToken(CalculatorEngine.formatDisplay(memoryValue)) }
                sciMiniButton("M+") { memoryValue += (Double(displayResult) ?? 0) }
                sciMiniButton("M-") { memoryValue -= (Double(displayResult) ?? 0) }
                sciMiniButton("π") { appendToken("pi") }
                sciMiniButton("e") { appendToken("e") }
            }
            .padding(.horizontal)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    sciMiniButton(secondFunctions ? "asin" : "sin") { appendToken(secondFunctions ? "asin(" : "sin(") }
                    sciMiniButton(secondFunctions ? "acos" : "cos") { appendToken(secondFunctions ? "acos(" : "cos(") }
                    sciMiniButton(secondFunctions ? "atan" : "tan") { appendToken(secondFunctions ? "atan(" : "tan(") }
                    sciMiniButton(secondFunctions ? "sinh" : "ln") { appendToken(secondFunctions ? "sinh(" : "ln(") }
                    sciMiniButton(secondFunctions ? "cosh" : "log₁₀") { appendToken(secondFunctions ? "cosh(" : "log10(") }
                }
                HStack(spacing: 6) {
                    sciMiniButton("x²") { appendToken("^2") }
                    sciMiniButton("x³") { appendToken("^3") }
                    sciMiniButton("xʸ") { appendToken("^") }
                    sciMiniButton(secondFunctions ? "∛x" : "√x") { appendToken(secondFunctions ? "cbrt(" : "sqrt(") }
                    sciMiniButton(secondFunctions ? "2ˣ" : "eˣ") { appendToken(secondFunctions ? "2^(" : "exp(") }
                }
                HStack(spacing: 6) {
                    sciMiniButton("10ˣ") { appendToken("10^(") }
                    sciMiniButton("log₂") { appendToken("log2(") }
                    sciMiniButton("n!") { appendToken("!") }
                    sciMiniButton("1/x") { wrapInverse() }
                    sciMiniButton("|x|") { appendToken("abs(") }
                }
            }
            .padding(.horizontal)

            VStack(spacing: 7) {
                keypadRow([("(", .utility), (")", .utility), ("AC", .utility), ("⌫", .utility), ("÷", .op)], expandHeight: expandKeys)
                keypadRow([("7", .digit), ("8", .digit), ("9", .digit), ("EE", .utility), ("×", .op)], expandHeight: expandKeys)
                keypadRow([("4", .digit), ("5", .digit), ("6", .digit), ("%", .utility), ("−", .op)], expandHeight: expandKeys)
                keypadRow([("1", .digit), ("2", .digit), ("3", .digit), ("±", .utility), ("+", .op)], expandHeight: expandKeys)
                keypadRow([("0", .digit), (".", .digit), ("=", .equals)], expandHeight: expandKeys)
            }
            .frame(maxWidth: .infinity, maxHeight: expandKeys ? .infinity : nil)
            .padding(.horizontal)
        }
    }

    // MARK: - 3. Programmer Mode (Full Page)

    private func programmerCalculatorBody(height: CGFloat) -> some View {
        let masked = progValue & progWidth.mask
        let hexStr = String(masked, radix: 16, uppercase: true)
        let decStr = progSigned ? "\(progWidth.formatSigned(masked))" : "\(masked)"
        let octStr = String(masked, radix: 8)
        let binStr = String(masked, radix: 2)
        let expandFits = progWidth == .w8 || progWidth == .w16

        return ScrollView(showsIndicators: !expandFits) {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Picker("Width", selection: $progWidth) {
                            ForEach(CalculatorBitWidth.allCases) { w in
                                Text(w.label).tag(w)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: progWidth) { _, newW in
                            progValue &= newW.mask
                        }

                        Toggle("Signed", isOn: $progSigned)
                            .labelsHidden()
                            .tint(store.activeAccent.primary)
                        Text(progSigned ? "INT" : "UINT")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                    }

                    baseRow("HEX", value: hexStr)
                    baseRow("DEC", value: decStr)
                    baseRow("OCT", value: octStr)
                    baseRow("BIN", value: binStr)

                    HStack(spacing: 8) {
                        Button {
                            let all = "HEX: 0x\(hexStr)\nDEC: \(decStr)\nOCT: \(octStr)\nBIN: \(binStr)"
                            copyCalcText(all, banner: store.l("Copied all bases"))
                        } label: {
                            Label(store.l("Copy All"), systemImage: "doc.on.doc")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(H2Theme.obsidianElevated, in: Capsule())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .buttonStyle(.plain)

                        Button {
                            recordHistory(
                                mode: .programmer,
                                expression: "DEC \(decStr) (0x\(hexStr))",
                                result: Double(decStr) ?? Double(masked),
                                formatted: "0x\(hexStr) | \(decStr)"
                            )
                            H2Haptic.success()
                        } label: {
                            Label(store.l("Save History"), systemImage: "clock.badge.checkmark")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                // Clickable Bit-Toggle Grid
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(store.l("Interactive Bit Grid (Tap any bit to flip)")).font(.caption.bold()).foregroundStyle(.secondary)
                        Spacer()
                        Button("Clear 0") { progValue = 0 }
                            .font(.caption2.bold())
                    }
                    let bitCount = progWidth.rawValue
                    let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 8)
                    LazyVGrid(columns: cols, spacing: 5) {
                        ForEach((0..<bitCount).reversed(), id: \.self) { bitIndex in
                            let isSet = ((progValue >> bitIndex) & 1) == 1
                            Button {
                                progValue ^= (UInt64(1) << bitIndex)
                                progValue &= progWidth.mask
                                H2Haptic.tap()
                            } label: {
                                VStack(spacing: 1) {
                                    Text(isSet ? "1" : "0")
                                        .font(.system(.caption, design: .monospaced, weight: .black))
                                        .foregroundStyle(isSet ? .white : .secondary)
                                    Text("\(bitIndex)")
                                        .font(.system(size: 8))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, minHeight: expandFits ? 34 : 28)
                                .background(isSet ? store.activeAccent.primary.opacity(0.6) : H2Theme.obsidianElevated, in: .rect(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)

                // Bitwise Operations & Keypad
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(["AND", "OR", "XOR", "<<", ">>", "NOT"], id: \.self) { op in
                            Button(op) { applyBitwiseOp(op) }
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .frame(minHeight: 40)
                                .background(progPendingOp == op ? store.activeAccent.primary : H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                                .foregroundStyle(.white)
                                .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 8) {
                        ForEach(["A", "B", "C", "D", "E", "F"], id: \.self) { hexDigit in
                            Button(hexDigit) { appendProgHexDigit(hexDigit) }
                                .font(.subheadline.monospaced().bold())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .frame(minHeight: 42)
                                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
                                .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 8) {
                        ForEach(["7", "8", "9", "4", "5", "6"], id: \.self) { d in
                            Button(d) { appendProgDecDigit(d) }
                                .font(.subheadline.monospaced().bold())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .frame(minHeight: 42)
                                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))
                                .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 8) {
                        ForEach(["1", "2", "3", "0"], id: \.self) { d in
                            Button(d) { appendProgDecDigit(d) }
                                .font(.subheadline.monospaced().bold())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .frame(minHeight: 42)
                                .background(H2Theme.obsidianSurface, in: .rect(cornerRadius: 10))
                                .buttonStyle(.plain)
                        }
                        Button("⌫") { progValue >>= 4 }
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .frame(minHeight: 42)
                            .background(Color.orange.opacity(0.22), in: .rect(cornerRadius: 10))
                            .buttonStyle(.plain)
                        Button("=") { finishProgBinaryOp() }
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .frame(minHeight: 42)
                            .background(store.activeAccent.primary, in: .rect(cornerRadius: 10))
                            .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: expandFits ? .infinity : nil)
            }
            .frame(maxWidth: .infinity, minHeight: max(320, height), alignment: .top)
            .padding(.horizontal)
            .padding(.bottom, 10)
        }
    }

    private func baseRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption.bold())
                .foregroundStyle(store.activeAccent.inkHighlight)
                .frame(width: 36, alignment: .leading)
            Text(value)
                .font(.system(.subheadline, design: .monospaced, weight: .bold))
                .textSelection(.enabled)
                .lineLimit(2)
            Spacer()
            Button {
                copyCalcText(value, banner: "\(label): \(store.l("Copied"))")
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .padding(5)
                    .background(H2Theme.obsidianElevated, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private func applyBitwiseOp(_ op: String) {
        if op == "NOT" {
            let before = progValue & progWidth.mask
            progValue = (~progValue) & progWidth.mask
            recordHistory(
                mode: .programmer,
                expression: "NOT 0x\(String(before, radix: 16, uppercase: true))",
                result: Double(progValue),
                formatted: "0x\(String(progValue, radix: 16, uppercase: true)) (\(progValue))"
            )
            return
        }
        progStoredOperand = progValue
        progPendingOp = op
        progValue = 0
    }

    private func finishProgBinaryOp() {
        guard let op = progPendingOp else { return }
        let lhs = progStoredOperand & progWidth.mask
        let rhs = progValue & progWidth.mask
        switch op {
        case "AND": progValue = (progStoredOperand & progValue) & progWidth.mask
        case "OR": progValue = (progStoredOperand | progValue) & progWidth.mask
        case "XOR": progValue = (progStoredOperand ^ progValue) & progWidth.mask
        case "<<": progValue = (progStoredOperand << min(63, progValue)) & progWidth.mask
        case ">>": progValue = (progStoredOperand >> min(63, progValue)) & progWidth.mask
        default: break
        }
        let hexRes = String(progValue, radix: 16, uppercase: true)
        recordHistory(
            mode: .programmer,
            expression: "0x\(String(lhs, radix: 16, uppercase: true)) \(op) 0x\(String(rhs, radix: 16, uppercase: true))",
            result: Double(progValue),
            formatted: "0x\(hexRes) (\(progValue))"
        )
        progPendingOp = nil
    }

    private func appendProgHexDigit(_ hex: String) {
        guard let v = UInt64(hex, radix: 16) else { return }
        progValue = ((progValue &* 16) &+ v) & progWidth.mask
    }

    private func appendProgDecDigit(_ dec: String) {
        guard let v = UInt64(dec) else { return }
        progValue = ((progValue &* 10) &+ v) & progWidth.mask
    }

    // MARK: - 4. Graphing Mode (Full Page)

    private func graphingCalculatorBody(height: CGFloat) -> some View {
        let canvasHeight = max(230, height * 0.45)
        let y1Val = CalculatorEngine.evaluate(graphExpr1, x: traceX, angleUnit: .rad)
        let y2Val = CalculatorEngine.evaluate(graphExpr2, x: traceX, angleUnit: .rad)
        let y1Str = y1Val.map { String(format: "%.4f", $0) } ?? "—"
        let y2Str = y2Val.map { String(format: "%.4f", $0) } ?? "—"

        return ScrollView {
            VStack(spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    Canvas { context, size in
                        let w = size.width
                        let h = size.height
                        let originX = w / 2 + graphOffsetX
                        let originY = h / 2 + graphOffsetY
                        let step = max(16.0, graphScale)

                        var gridPath = Path()
                        var gx = originX.truncatingRemainder(dividingBy: step)
                        while gx < w {
                            gridPath.move(to: CGPoint(x: gx, y: 0))
                            gridPath.addLine(to: CGPoint(x: gx, y: h))
                            gx += step
                        }
                        var gy = originY.truncatingRemainder(dividingBy: step)
                        while gy < h {
                            gridPath.move(to: CGPoint(x: 0, y: gy))
                            gridPath.addLine(to: CGPoint(x: w, y: gy))
                            gy += step
                        }
                        context.stroke(gridPath, with: .color(.white.opacity(0.08)), lineWidth: 1)

                        var axes = Path()
                        axes.move(to: CGPoint(x: 0, y: originY))
                        axes.addLine(to: CGPoint(x: w, y: originY))
                        axes.move(to: CGPoint(x: originX, y: 0))
                        axes.addLine(to: CGPoint(x: originX, y: h))
                        context.stroke(axes, with: .color(.white.opacity(0.35)), lineWidth: 1.5)

                        let formulas: [(String, Color)] = [
                            (graphExpr1, .cyan),
                            (graphExpr2, .orange),
                            (graphExpr3, Color(red: 0.75, green: 0.48, blue: 1.0))
                        ]
                        for (formula, color) in formulas where !formula.trimmingCharacters(in: .whitespaces).isEmpty {
                            var path = Path()
                            var started = false
                            for px in stride(from: 0.0, through: w, by: 2.0) {
                                let xVal = (px - originX) / graphScale
                                if let yVal = CalculatorEngine.evaluate(formula, x: xVal, angleUnit: .rad),
                                   yVal.isFinite, abs(yVal) < 1e4 {
                                    let py = originY - yVal * graphScale
                                    if py >= -h && py <= 2 * h {
                                        if started {
                                            path.addLine(to: CGPoint(x: px, y: py))
                                        } else {
                                            path.move(to: CGPoint(x: px, y: py))
                                            started = true
                                        }
                                    } else {
                                        started = false
                                    }
                                } else {
                                    started = false
                                }
                            }
                            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        }

                        let tracePx = originX + traceX * graphScale
                        var traceLine = Path()
                        traceLine.move(to: CGPoint(x: tracePx, y: 0))
                        traceLine.addLine(to: CGPoint(x: tracePx, y: h))
                        context.stroke(traceLine, with: .color(.yellow.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                        for (formula, color) in formulas where !formula.trimmingCharacters(in: .whitespaces).isEmpty {
                            if let yVal = CalculatorEngine.evaluate(formula, x: traceX, angleUnit: .rad), yVal.isFinite {
                                let tracePy = originY - yVal * graphScale
                                let dot = CGRect(x: tracePx - 5, y: tracePy - 5, width: 10, height: 10)
                                context.fill(Path(ellipseIn: dot), with: .color(color))
                                context.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 1.5)
                            }
                        }
                    }
                    .frame(height: canvasHeight)
                    .background(Color.black.opacity(0.55), in: .rect(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(H2Theme.subtleStroke, lineWidth: 1))
                    .gesture(
                        DragGesture().onChanged { val in
                            graphOffsetX += val.translation.width * 0.1
                            graphOffsetY += val.translation.height * 0.1
                        }
                    )

                    HStack(spacing: 6) {
                        Button { graphScale = min(140, graphScale * 1.25) } label: { Image(systemName: "plus.magnifyingglass") }
                        Button { graphScale = max(12, graphScale * 0.8) } label: { Image(systemName: "minus.magnifyingglass") }
                        Button {
                            graphScale = 40
                            graphOffsetX = 0
                            graphOffsetY = 0
                        } label: { Image(systemName: "arrow.counterclockwise") }
                    }
                    .font(.caption.bold())
                    .padding(8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(8)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(String(format: "Trace x = %.2f   |   y₁ = %@   |   y₂ = %@", traceX, y1Str, y2Str))
                        .font(.caption.monospaced().bold())
                        .foregroundStyle(.yellow)
                    Slider(value: $traceX, in: -8...8, step: 0.1)
                        .tint(.yellow)

                    HStack(spacing: 8) {
                        Button {
                            let summary = String(format: "x=%.2f: y1(%@)=%@, y2(%@)=%@", traceX, graphExpr1, y1Str, graphExpr2, y2Str)
                            copyCalcText(summary, banner: store.l("Copied trace"))
                        } label: {
                            Label(store.l("Copy Trace"), systemImage: "doc.on.doc")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(H2Theme.obsidianElevated, in: Capsule())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .buttonStyle(.plain)

                        Button {
                            let val = y1Val ?? 0
                            recordHistory(
                                mode: .graphing,
                                expression: "\(graphExpr1) @ x=\(String(format: "%.2f", traceX))",
                                result: val,
                                formatted: y1Str
                            )
                            H2Haptic.success()
                        } label: {
                            Label(store.l("Save History"), systemImage: "clock.badge.checkmark")
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                VStack(spacing: 8) {
                    graphFormulaField(label: "y₁ =", text: $graphExpr1, color: .cyan)
                    graphFormulaField(label: "y₂ =", text: $graphExpr2, color: .orange)
                    graphFormulaField(label: "y₃ =", text: $graphExpr3, color: Color(red: 0.75, green: 0.48, blue: 1.0))
                }
                .padding(12)
                .h2ObsidianCard(cornerRadius: 16, accent: store.activeAccent)

                inlineRecentHistoryCard(for: .graphing)
            }
            .frame(maxWidth: .infinity, minHeight: max(320, height), alignment: .top)
            .padding(.horizontal)
            .padding(.bottom, 16)
        }
    }

    private func graphFormulaField(label: String, text: Binding<String>, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.subheadline.monospaced().bold())
                .foregroundStyle(color)
                .frame(width: 40)
            TextField("e.g. sin(x) or x^2 - 3", text: text)
                .font(.system(.subheadline, design: .monospaced))
                .autocorrectionDisabled(true)
                .padding(8)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 8))
        }
    }

    // MARK: - 5. Finance & Unit Converter Modes (Full Page)

    private func financeConverterBody(height: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("Finance Tool", selection: $financeTool) {
                    ForEach(FinanceTool.allCases) { t in
                        Text(store.l(t.rawValue)).tag(t)
                    }
                }
                .pickerStyle(.segmented)

                switch financeTool {
                case .loan:
                    loanCalculatorCard
                case .compound:
                    compoundCalculatorCard
                case .tipTax:
                    tipTaxCalculatorCard
                case .units:
                    unitConverterCard
                }

                inlineRecentHistoryCard(for: .finance)
            }
            .frame(maxWidth: .infinity, minHeight: max(320, height), alignment: .top)
            .padding(.horizontal)
            .padding(.bottom, 20)
        }
    }

    private func unitsFXBody(height: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                unitConverterCard
                inlineRecentHistoryCard(for: .unitsFX)
            }
            .frame(maxWidth: .infinity, minHeight: max(320, height), alignment: .top)
            .padding(.horizontal)
            .padding(.bottom, 20)
        }
    }

    private var loanCalculatorCard: some View {
        let p = Double(loanPrincipal) ?? 0
        let apr = Double(loanAPR) ?? 0
        let m = max(1, Int(loanMonths) ?? 12)
        let emi = CalculatorEngine.loanMonthlyPayment(principal: p, annualRatePercent: apr, months: m)
        let total = emi * Double(m)
        let interest = max(0, total - p)
        let summaryText = "Loan \(p.formattedCurrency()) @ \(apr)% for \(m)m -> \(emi.formattedCurrency())/mo (Interest \(interest.formattedCurrency()), Total \(total.formattedCurrency()))"

        return VStack(alignment: .leading, spacing: 12) {
            Text(store.l("Loan & Line of Credit EMI")).h2Heading()

            if !store.debts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.debts.filter { $0.totalBalance > 0 }) { debt in
                            Button("Fill \(debt.name)") {
                                loanPrincipal = String(format: "%.0f", debt.totalBalance)
                                loanAPR = String(format: "%.2f", debt.interestRateAPR)
                            }
                            .font(.caption2.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(store.activeAccent.primary.opacity(0.2), in: Capsule())
                        }
                    }
                }
            }

            financeInput("Principal Amount", text: $loanPrincipal)
            financeInput("Annual Interest Rate (%)", text: $loanAPR)
            financeInput("Term (Months)", text: $loanMonths)

            Divider()
            HStack {
                statBox("Monthly Payment", value: emi.formattedCurrency(), tint: store.activeAccent.inkHighlight)
                statBox("Total Interest", value: interest.formattedCurrency(), tint: .orange)
                statBox("Total Payback", value: total.formattedCurrency(), tint: .green)
            }

            historyAndCopyActionBar(
                copyText: summaryText,
                copyBanner: store.l("Copied loan calculation"),
                onSave: {
                    recordHistory(
                        mode: .finance,
                        expression: "Loan \(p.formattedCurrency()) @ \(apr)% (\(m)m)",
                        result: emi,
                        formatted: "\(emi.formattedCurrency())/mo"
                    )
                }
            )
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var compoundCalculatorCard: some View {
        let p = Double(compPrincipal) ?? 0
        let m = Double(compMonthly) ?? 0
        let r = Double(compAPR) ?? 0
        let y = Double(compYears) ?? 10
        let fv = CalculatorEngine.compoundFutureValue(principal: p, monthlyContribution: m, annualRatePercent: r, years: y)
        let contributed = p + m * 12 * y
        let profit = max(0, fv - contributed)
        let summaryText = "Compound \(p.formattedCurrency()) + \(m.formattedCurrency())/mo @ \(r)% for \(y)y -> \(fv.formattedCurrency()) (Profit \(profit.formattedCurrency()))"

        return VStack(alignment: .leading, spacing: 12) {
            Text(store.l("Compound Savings & Investing")).h2Heading()
            financeInput("Starting Principal", text: $compPrincipal)
            financeInput("Monthly Contribution", text: $compMonthly)
            financeInput("Expected Return (%/yr)", text: $compAPR)
            financeInput("Years", text: $compYears)

            Divider()
            HStack {
                statBox("Projected Value", value: fv.formattedCurrency(), tint: .green)
                statBox("Contributed", value: contributed.formattedCurrency(), tint: .cyan)
                statBox("Growth Earned", value: profit.formattedCurrency(), tint: store.activeAccent.inkHighlight)
            }

            historyAndCopyActionBar(
                copyText: summaryText,
                copyBanner: store.l("Copied compound result"),
                onSave: {
                    recordHistory(
                        mode: .finance,
                        expression: "Compound \(p.formattedCurrency()) + \(m.formattedCurrency())/mo (\(y)y)",
                        result: fv,
                        formatted: fv.formattedCurrency()
                    )
                }
            )
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var tipTaxCalculatorCard: some View {
        let sub = Double(billSubtotal) ?? 0
        let tax = sub * (taxPercent / 100.0)
        let tip = sub * (tipPercent / 100.0)
        let total = sub + tax + tip
        let perPerson = total / Double(max(1, splitPeople))
        let summaryText = "Bill \(sub.formattedCurrency()) + \(Int(taxPercent))% tax + \(Int(tipPercent))% tip -> Total \(total.formattedCurrency()) (\(splitPeople)p = \(perPerson.formattedCurrency())/person)"

        return VStack(alignment: .leading, spacing: 12) {
            Text(store.l("Tip, Tax & Bill Split")).h2Heading()
            financeInput("Subtotal ($)", text: $billSubtotal)

            VStack(alignment: .leading, spacing: 4) {
                Text("Tax: \(Int(taxPercent.rounded()))%").font(.caption.bold())
                Slider(value: $taxPercent, in: 0...25, step: 0.5).tint(store.activeAccent.primary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Tip: \(Int(tipPercent.rounded()))%").font(.caption.bold())
                Slider(value: $tipPercent, in: 0...35, step: 1).tint(.green)
            }
            Stepper("Split between \(splitPeople) people", value: $splitPeople, in: 1...20)

            Divider()
            HStack {
                statBox("Total Bill", value: total.formattedCurrency(), tint: store.activeAccent.inkHighlight)
                statBox("Per Person", value: perPerson.formattedCurrency(), tint: .green)
            }

            historyAndCopyActionBar(
                copyText: summaryText,
                copyBanner: store.l("Copied bill split"),
                onSave: {
                    recordHistory(
                        mode: .finance,
                        expression: "Bill \(sub.formattedCurrency()) (÷\(splitPeople))",
                        result: perPerson,
                        formatted: perPerson.formattedCurrency()
                    )
                }
            )

            Button {
                let catId = store.categories.first?.id ?? UUID()
                store.addTransaction(AppTransaction(title: "Split Bill", amount: perPerson, type: .expense, categoryId: catId, date: Date(), notes: "Calculator Pro Tip & Tax"))
                H2Haptic.success()
                loggedBanner = "Logged \(perPerson.formattedCurrency()) as expense"
            } label: {
                Label("Log Share to Budget", systemImage: "plus.circle.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    private var unitConverterCard: some View {
        let units = UnitFXConverterEngine.units(for: unitFXCategory)
        let inputVal = Double(unitInput) ?? 0
        let fIdx = min(max(0, fromUnitIdx), max(0, units.count - 1))
        let tIdx = min(max(0, toUnitIdx), max(0, units.count - 1))
        let converted = UnitFXConverterEngine.convert(
            inputVal,
            category: unitFXCategory,
            fromIndex: fIdx,
            toIndex: tIdx
        )
        let formattedOut = units.isEmpty ? "0" : "\(CalculatorEngine.formatDisplay(converted)) \(units[tIdx].name)"
        let fromName = units.isEmpty ? "" : units[fIdx].name

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.l("Unit & Currency Converter")).h2Heading()
                Spacer()
                if unitFXCategory == .currency {
                    Button {
                        guard !isRefreshingFX else { return }
                        isRefreshingFX = true
                        Task {
                            await SupportedCurrency.refreshLiveRates()
                            store.syncExternalSurfaces()
                            isRefreshingFX = false
                            H2Haptic.success()
                        }
                    } label: {
                        Label(isRefreshingFX ? store.l("Syncing…") : SupportedCurrency.fxRateSourceLabel, systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption2.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(store.activeAccent.primary.opacity(0.2), in: Capsule())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(UnitFXCategory.allCases) { cat in
                        let selected = unitFXCategory == cat
                        Button {
                            H2Haptic.tap()
                            unitFXCategory = cat
                            fromUnitIdx = 0
                            toUnitIdx = min(1, max(0, UnitFXConverterEngine.units(for: cat).count - 1))
                        } label: {
                            Text(store.l(cat.rawValue))
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(selected ? store.activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            financeInput("Value", text: $unitInput)

            HStack(spacing: 10) {
                Picker("From", selection: $fromUnitIdx) {
                    ForEach(units.indices, id: \.self) { idx in
                        Text(units[idx].name).tag(idx)
                    }
                }
                .pickerStyle(.menu)

                Button {
                    H2Haptic.tap()
                    let oldFrom = fIdx
                    fromUnitIdx = tIdx
                    toUnitIdx = oldFrom
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption.bold())
                        .padding(8)
                        .background(store.activeAccent.primary.opacity(0.22), in: Circle())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
                .buttonStyle(.plain)

                Picker("To", selection: $toUnitIdx) {
                    ForEach(units.indices, id: \.self) { idx in
                        Text(units[idx].name).tag(idx)
                    }
                }
                .pickerStyle(.menu)
            }

            if !units.isEmpty {
                Text(formattedOut)
                    .font(.system(.title, design: .rounded, weight: .black))
                    .foregroundStyle(.green)
                    .monospacedDigit()

                historyAndCopyActionBar(
                    copyText: "\(CalculatorEngine.formatDisplay(inputVal)) \(fromName) = \(formattedOut)",
                    copyBanner: store.l("Copied conversion"),
                    onSave: {
                        recordHistory(
                            mode: .unitsFX,
                            expression: "\(CalculatorEngine.formatDisplay(inputVal)) \(fromName) → \(units[tIdx].name)",
                            result: converted,
                            formatted: formattedOut
                        )
                    }
                )

                Divider()
                Text(store.l("All Conversions")).font(.caption.bold()).foregroundStyle(.secondary)
                VStack(spacing: 6) {
                    ForEach(units.indices.prefix(8), id: \.self) { idx in
                        let val = UnitFXConverterEngine.convert(inputVal, category: unitFXCategory, fromIndex: fIdx, toIndex: idx)
                        let valStr = CalculatorEngine.formatDisplay(val)
                        HStack {
                            Text(units[idx].name)
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(valStr)
                                .font(.caption.monospacedDigit().bold())
                            Button {
                                copyCalcText("\(valStr) \(units[idx].name)", banner: "\(store.l("Copied")) \(valStr)")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption2)
                                    .foregroundStyle(store.activeAccent.inkHighlight)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 8))
                    }
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    // MARK: - Inline History & Copy Helpers

    private func historyAndCopyActionBar(copyText: String, copyBanner: String, onSave: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Button {
                copyCalcText(copyText, banner: copyBanner)
            } label: {
                Label(store.l("Copy"), systemImage: "doc.on.doc")
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(H2Theme.obsidianElevated, in: Capsule())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            .buttonStyle(.plain)

            Button {
                onSave()
                H2Haptic.success()
            } label: {
                Label(store.l("Save History"), systemImage: "clock.badge.checkmark")
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                    .foregroundStyle(store.activeAccent.inkHighlight)
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    @ViewBuilder
    private func inlineRecentHistoryCard(for filterMode: CalcMode? = nil) -> some View {
        let items = filterMode == nil ? tape : tape.filter { $0.modeLabel == filterMode?.rawValue }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(store.l("History"), systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.bold())
                    .foregroundStyle(store.activeAccent.inkHighlight)
                Spacer()
                if !items.isEmpty {
                    Button {
                        copyCalcText(CalculatorEngine.formatCopyAll(entries: items), banner: "\(store.l("Copied")) \(items.count)")
                    } label: {
                        Label(store.l("Copy All"), systemImage: "doc.on.doc.fill")
                            .font(.caption2.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                    .buttonStyle(.plain)
                }
                Button(store.l("See All")) {
                    showingHistorySheet = true
                }
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            }

            if items.isEmpty {
                Text(store.l("Saved calculations appear here. Tap Copy on any row or Copy All."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items.prefix(5)) { entry in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.expression)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("= \(entry.formattedResult)")
                                .font(.subheadline.monospacedDigit().bold())
                                .lineLimit(1)
                        }
                        Spacer()
                        Button {
                            copyCalcText(entry.formattedResult, banner: "\(store.l("Copied")): \(entry.formattedResult)")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.bold())
                                .padding(7)
                                .background(H2Theme.obsidianElevated, in: Circle())
                                .foregroundStyle(store.activeAccent.inkHighlight)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(9)
                    .background(H2Theme.obsidianElevated.opacity(0.65), in: .rect(cornerRadius: 10))
                }
            }
        }
        .padding(14)
        .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
    }

    // MARK: - Keypad Helpers

    private enum KeyStyle { case digit, op, utility, equals }

    private func keypadRow(_ items: [(String, KeyStyle)], expandHeight: Bool = false) -> some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.0) { title, style in
                Button {
                    pressKey(title)
                } label: {
                    Text(title)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .frame(maxWidth: .infinity, maxHeight: expandHeight ? .infinity : nil)
                        .frame(minHeight: 50)
                        .background(keyColor(style), in: .rect(cornerRadius: 16))
                        .foregroundStyle(style == .utility ? H2Theme.primaryText : .white)
                }
                .buttonStyle(.h2Press)
            }
        }
        .frame(maxHeight: expandHeight ? .infinity : nil)
    }

    private func sciMiniButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            H2Haptic.rigid(0.68)
            action()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 12))
                .foregroundStyle(store.activeAccent.inkHighlight)
        }
        .buttonStyle(.h2Press)
    }

    private func keyColor(_ style: KeyStyle) -> Color {
        switch style {
        case .digit: return H2Theme.obsidianSurface
        case .op: return store.activeAccent.primary.opacity(0.65)
        case .utility: return H2Theme.obsidianElevated
        case .equals: return Color.green
        }
    }

    private func pressKey(_ key: String) {
        switch key {
        case "AC":
            H2Haptic.soft(0.75)
            expression = ""
            displayResult = "0"
        case "⌫":
            H2Haptic.soft(0.55)
            if !expression.isEmpty {
                expression.removeLast()
                livePreview()
            }
        case "±":
            H2Haptic.rigid(0.65)
            if expression.hasPrefix("-") {
                expression.removeFirst()
            } else if !expression.isEmpty {
                expression = "-(\(expression))"
            }
            livePreview()
        case "EE":
            H2Haptic.rigid(0.65)
            expression += "E"
        case "=":
            if let value = CalculatorEngine.evaluate(expression, angleUnit: angleUnit) {
                H2Haptic.heavy(0.92)
                let formatted = CalculatorEngine.formatDisplay(value)
                recordHistory(mode: mode, expression: expression, result: value, formatted: formatted)
                displayResult = formatted
                expression = formatted
            } else {
                H2Haptic.failure()
                displayResult = "Error"
            }
        case "+", "-", "×", "÷", "(", ")":
            H2Haptic.rigid(0.72)
            expression += key
            livePreview()
        default:
            H2Haptic.light(0.56)
            expression += key
            livePreview()
        }
    }

    private func recordHistory(mode: CalcMode, expression: String, result: Double, formatted: String) {
        let entry = CalcTapeEntry(
            modeLabel: mode.rawValue,
            expression: expression,
            result: result,
            formattedResult: formatted,
            createdAt: Date()
        )
        tape.insert(entry, at: 0)
        if tape.count > 120 { tape = Array(tape.prefix(120)) }
        CalculatorEngine.saveHistory(tape)
        loggedBanner = "\(store.l("Saved")): \(formatted)"
    }

    private func copyCalcText(_ text: String, banner: String) {
        #if canImport(UIKit) && !os(tvOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        H2Haptic.doubleTap()
        loggedBanner = banner
    }

    private func appendToken(_ token: String) {
        expression += token
        livePreview()
    }

    private func wrapInverse() {
        if expression.isEmpty {
            expression = "1/("
        } else {
            expression = "1/(\(expression))"
            livePreview()
        }
    }

    private func livePreview() {
        if expression.isEmpty {
            displayResult = "0"
            return
        }
        if let value = CalculatorEngine.evaluate(expression, angleUnit: angleUnit) {
            displayResult = CalculatorEngine.formatDisplay(value)
        }
    }

    private func financeInput(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.l(title)).font(.caption.bold()).foregroundStyle(.secondary)
            TextField(title, text: text)
                .h2DecimalKeyboard()
                .padding(10)
                .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
        }
    }

    private func statBox(_ title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(store.l(title)).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.bold()).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(H2Theme.obsidianElevated, in: .rect(cornerRadius: 10))
    }
}

// MARK: - Universal History & Copy Sheet

private struct CalcHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @Binding var entries: [CalcTapeEntry]
    let activeAccent: H2ThemeAccent
    var onCopyText: (String, String) -> Void
    var onSelectEntry: (CalcTapeEntry) -> Void
    var onClearAll: () -> Void

    @State private var selectedModeFilter: String = "All"
    @State private var toastMessage: String?

    private var filteredEntries: [CalcTapeEntry] {
        if selectedModeFilter == "All" { return entries }
        return entries.filter { $0.modeLabel == selectedModeFilter }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: activeAccent)

                VStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["All"] + CalculatorProView.CalcMode.allCases.map(\.rawValue), id: \.self) { label in
                                let selected = selectedModeFilter == label
                                Button {
                                    selectedModeFilter = label
                                } label: {
                                    Text(store.l(label))
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(selected ? activeAccent.primary : H2Theme.obsidianElevated, in: Capsule())
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal)
                    }

                    if !filteredEntries.isEmpty {
                        HStack(spacing: 8) {
                            Button {
                                let text = CalculatorEngine.formatCopyAll(entries: filteredEntries)
                                onCopyText(text, "\(store.l("Copied")) \(filteredEntries.count)")
                                toastMessage = "\(store.l("Copied")) \(filteredEntries.count)"
                            } label: {
                                Label(store.l("Copy All"), systemImage: "doc.on.doc.fill")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(activeAccent.primary, in: .rect(cornerRadius: 12))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)

                            Button(role: .destructive) {
                                if selectedModeFilter == "All" {
                                    onClearAll()
                                } else {
                                    entries.removeAll { $0.modeLabel == selectedModeFilter }
                                    CalculatorEngine.saveHistory(entries)
                                }
                            } label: {
                                Label(store.l("Clear"), systemImage: "trash")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Color.red.opacity(0.2), in: .rect(cornerRadius: 12))
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal)
                    }

                    if let toastMessage {
                        Text(toastMessage)
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                    }

                    if filteredEntries.isEmpty {
                        Spacer()
                        ContentUnavailableView(
                            store.l("No Calculation History"),
                            systemImage: "clock.arrow.circlepath",
                            description: Text(store.l("Evaluate an expression or save from any calculator mode to build history."))
                        )
                        Spacer()
                    } else {
                        List {
                            ForEach(filteredEntries) { entry in
                                HStack(spacing: 10) {
                                    Button {
                                        onSelectEntry(entry)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(store.l(entry.modeLabel))
                                                    .font(.system(size: 10, weight: .bold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(activeAccent.primary.opacity(0.2), in: Capsule())
                                                    .foregroundStyle(activeAccent.inkHighlight)
                                                Text(entry.createdAt, style: .time)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Text(entry.expression)
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                            Text(entry.formattedResult)
                                                .font(.headline.monospacedDigit())
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        onCopyText(entry.formattedResult, "\(store.l("Copied")): \(entry.formattedResult)")
                                        toastMessage = "\(store.l("Copied")): \(entry.formattedResult)"
                                    } label: {
                                        Image(systemName: "doc.on.doc")
                                            .font(.caption.bold())
                                            .padding(8)
                                            .background(H2Theme.obsidianElevated, in: Circle())
                                            .foregroundStyle(activeAccent.inkHighlight)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        let eq = CalculatorEngine.formatCopyLine(for: entry)
                                        onCopyText(eq, store.l("Copied equation"))
                                        toastMessage = store.l("Copied equation")
                                    } label: {
                                        Image(systemName: "equal.circle")
                                            .font(.caption.bold())
                                            .padding(8)
                                            .background(H2Theme.obsidianElevated, in: Circle())
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .listRowBackground(H2Theme.obsidianSurface)
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle(store.l("Calculation History"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }
}
