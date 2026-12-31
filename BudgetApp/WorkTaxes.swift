import CoreTransferable
import Foundation
import UniformTypeIdentifiers

// MARK: - What gets saved

/// Jobs, pay, work driving & tax receipts. Syncs with BUDget Cloud when that's on.
struct WorkLog: Codable, Equatable, Sendable {
    var jobs: [WorkJob] = []
    var pay: [PayEntry] = []
    var costs: [TaxCost] = []
    /// Everything the car drove in a year, for work or not.
    var totalKilometres: [Int: Double] = [:]
    /// The share of gig profit to put aside for tax. The person's own choice.
    var setAsidePercent: Double = 20
    /// Imported or manually entered official tax slips (T4, T1, T4A, T5, T5007, T2202, RRSP, W-2, 1099, etc.).
    var taxDocuments: [TaxDocumentRecord]? = nil
    /// Preferred tax jurisdiction code (e.g. "ON", "AB", "QC", "BC", "US").
    var provinceCode: String? = nil

    var isEmpty: Bool {
        jobs.isEmpty
            && pay.isEmpty
            && costs.isEmpty
            && totalKilometres.isEmpty
            && setAsidePercent == 20
            && (taxDocuments?.isEmpty ?? true)
            && provinceCode == nil
    }

    func converted(_ convert: (Double) -> Double) -> WorkLog {
        var copy = self
        copy.jobs = jobs.map { var job = $0; job.hourlyRate = convert(job.hourlyRate); return job }
        copy.pay = pay.map { var entry = $0; entry.earned = convert(entry.earned); entry.takenOff = convert(entry.takenOff); return entry }
        copy.costs = costs.map { var cost = $0; cost.amount = convert(cost.amount); cost.paidBack = convert(cost.paidBack); return cost }
        copy.taxDocuments = taxDocuments?.map { $0.converted(convert) }
        return copy
    }
}

struct WorkJob: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id = UUID()
    var name: String
    /// DoorDash, Uber Eats, freelancing: no tax is taken off, & work costs can be claimed.
    var isSelfEmployed = false
    var hourlyRate: Double = 0
}

struct PayEntry: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var jobID: UUID
    var date = Date()
    var hours: Double = 0
    /// Before tax. Tips included.
    var earned: Double = 0
    /// Tax, CPP & EI on the pay stub.
    var takenOff: Double = 0
    var kilometres: Double = 0
    /// Where & why, for the driving log.
    var note = ""
}

struct TaxCost: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var kind: TaxCostKind
    var date = Date()
    var amount: Double = 0
    /// For a phone plan that's also used at home.
    var workPercent: Double = 100
    /// What insurance paid back.
    var paidBack: Double = 0
    var note = ""
    /// A donation with an official receipt from a registered charity. Only those count at tax time.
    var isOfficial: Bool?
    var isZakat: Bool?
}

enum TaxCostKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case gas, maintenance, carInsurance, registration, parking, phone, supplies, otherWork
    case medicine, medical, tuition, studentLoanInterest, donation

    enum Group: Sendable { case car, work, health, other }

    var id: String { rawValue }

    var group: Group {
        switch self {
        case .gas, .maintenance, .carInsurance, .registration: .car
        case .parking, .phone, .supplies, .otherWork: .work
        case .medicine, .medical: .health
        case .tuition, .studentLoanInterest, .donation: .other
        }
    }

    var isWork: Bool { group == .car || group == .work }

    var title: String {
        switch self {
        case .gas: "Gas"
        case .maintenance: "Car maintenance"
        case .carInsurance: "Car insurance"
        case .registration: "Licence & registration"
        case .parking: "Parking while working"
        case .phone: "Phone plan"
        case .supplies: "Bags, mounts & supplies"
        case .otherWork: "Other work cost"
        case .medicine: "Prescription medicine"
        case .medical: "Doctor, dentist & glasses"
        case .tuition: "Tuition"
        case .studentLoanInterest: "Student loan interest"
        case .donation: "Donation"
        }
    }

    var icon: String {
        switch self {
        case .gas: "fuelpump.fill"
        case .maintenance: "wrench.and.screwdriver.fill"
        case .carInsurance: "checkmark.shield.fill"
        case .registration: "car.fill"
        case .parking: "parkingsign.circle.fill"
        case .phone: "iphone"
        case .supplies: "bag.fill"
        case .otherWork: "briefcase.fill"
        case .medicine: "pills.fill"
        case .medical: "cross.case.fill"
        case .tuition: "graduationcap.fill"
        case .studentLoanInterest: "building.columns.fill"
        case .donation: "heart.fill"
        }
    }

    var tip: String {
        switch self {
        case .gas, .maintenance, .carInsurance, .registration: "Enter the full amount. BUDget works out the work share from your kilometres."
        case .parking: "Only parking paid while working. It isn't split by kilometres."
        case .phone: "Only the share you use for work counts."
        case .supplies, .otherWork: "Only things bought to do the job."
        case .medicine: "Medicine a doctor or dentist prescribed & a pharmacist recorded. Most things off the shelf don't count."
        case .medical: "Only the part insurance didn't pay back."
        case .tuition: "Your school's T2202 slip has the official amount."
        case .studentLoanInterest: "Interest on government student loans. Bank loans & credit lines don't count."
        case .donation: "Registered charities only. Keep the official receipt."
        }
    }
}

extension GrowthPlan {
    /// Empty means nothing is stored, so older saves & empty budgets stay the same.
    var workLog: WorkLog {
        get { work ?? WorkLog() }
        set { work = newValue.isEmpty ? nil : newValue }
    }
}

// MARK: - The year in numbers

struct TaxYear: Equatable, Sendable {
    let year: Int
    var jobPay = 0.0
    var takenOff = 0.0
    var gigPay = 0.0
    var gigHours = 0.0
    var workKilometres = 0.0
    /// Work kilometres out of all kilometres, or `nil` until the total is known.
    var carShare: Double?
    var carCosts = 0.0
    var otherWorkCosts = 0.0
    var health = 0.0
    var tuition = 0.0
    var loanInterest = 0.0
    var donations = 0.0

    var carClaim: Double { carCosts * (carShare ?? 0) }
    var gigProfit: Double { gigPay - carClaim - otherWorkCosts }
    var gigProfitPerHour: Double? { gigHours > 0 ? gigProfit / gigHours : nil }
    /// A rough net income. Other income & deductions change the real one.
    var roughIncome: Double { max(0, jobPay + gigProfit) }

    /// Medical costs only count above this: 3% of net income, or the yearly amount if that's lower.
    /// https://www.canada.ca/line-33099
    var healthThreshold: Double { min(roughIncome * 0.03, Self.healthLimit(year)) }
    var healthClaim: Double { max(0, health - healthThreshold) }

    static func healthLimit(_ year: Int) -> Double { year <= 2025 ? 2_834 : 2_890 }
    /// Delivery-only drivers register for GST/HST above this, over four calendar quarters.
    static let salesTaxLimit = 30_000.0

    init(_ log: WorkLog, year: Int, calendar: Calendar = .current) {
        self.year = year
        func isThisYear(_ date: Date) -> Bool { calendar.component(.year, from: date) == year }
        let gigs = Set(log.jobs.filter(\.isSelfEmployed).map(\.id))
        for entry in log.pay where isThisYear(entry.date) {
            if gigs.contains(entry.jobID) {
                gigPay += entry.earned
                gigHours += entry.hours
                workKilometres += entry.kilometres
            } else {
                jobPay += entry.earned
                takenOff += entry.takenOff
            }
        }
        if let total = log.totalKilometres[year], total > 0 { carShare = min(1, workKilometres / total) }
        for cost in log.costs where isThisYear(cost.date) {
            switch cost.kind.group {
            case .car: carCosts += cost.amount
            case .work: otherWorkCosts += cost.amount * min(max(cost.workPercent, 0), 100) / 100
            case .health: health += max(0, cost.amount - cost.paidBack)
            case .other:
                switch cost.kind {
                case .tuition: tuition += cost.amount
                case .studentLoanInterest: loanInterest += cost.amount
                default: if cost.isOfficial == true { donations += cost.amount }
                }
            }
        }
    }
}

// MARK: - Sharing with an accountant

/// Made in memory when shared, so no copy is left behind on the phone.
nonisolated struct TaxExport: Transferable, Sendable {
    let year: Int
    let csv: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.csv.utf8) }
            .suggestedFileName { "BUDget taxes \($0.year).csv" }
    }
}

nonisolated struct TaxSummaryCSVExport: Transferable, Sendable {
    let year: Int
    let csv: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.csv.utf8) }
            .suggestedFileName { "BUDget tax deductions \($0.year).csv" }
    }
}

extension WorkLog {
    func export(year: Int, calendar: Calendar = .current) -> TaxExport {
        let day = Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()
        func number(_ value: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value) }
        /// Quoted, & never starting with a sign a spreadsheet would run as a formula.
        func text(_ value: String) -> String {
            let safe = value.first.map { "=+-@\t\r".contains($0) } == true ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let byID = Dictionary(jobs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var rows = ["Date,Type,Name,Amount,Taken off or paid back,Work %,Hours,Work km,Note"]
        for entry in pay.sorted(by: { $0.date < $1.date }) where calendar.component(.year, from: entry.date) == year {
            let job = byID[entry.jobID]
            rows.append([entry.date.formatted(day), job?.isSelfEmployed == true ? "Self-employed income" : "Job income", text(job?.name ?? ""),
                         number(entry.earned), number(entry.takenOff), "", number(entry.hours), number(entry.kilometres), text(entry.note)].joined(separator: ","))
        }
        for cost in costs.sorted(by: { $0.date < $1.date }) where calendar.component(.year, from: cost.date) == year {
            let type = switch cost.kind.group {
            case .car: "Car cost"
            case .work: "Work cost"
            case .health: "Medical"
            case .other: "Other"
            }
            rows.append([cost.date.formatted(day), type, text(cost.kind.title), number(cost.amount), number(cost.paidBack),
                         cost.kind.group == .work ? number(cost.workPercent) : "", "", "", text(cost.note)].joined(separator: ","))
        }
        if let total = totalKilometres[year] { rows.append("\(year),Total km driven,,,,,,\(number(total)),") }
        for slip in (taxDocuments ?? []).filter({ $0.taxYear == year }) {
            let mainAmt = slip.primaryReportedAmount
            rows.append(["\(slip.taxYear)-12-31", text(slip.slipType.shortCode), text(slip.issuerName.isEmpty ? slip.slipType.title : slip.issuerName),
                         number(mainAmt), number(slip.taxDeducted), "", "", "", text(slip.notes)].joined(separator: ","))
        }
        return TaxExport(year: year, csv: rows.joined(separator: "\r\n") + "\r\n")
    }

    func exportDeductionSummary(year: Int, calendar: Calendar = .current) -> TaxSummaryCSVExport {
        let tax = TaxYear(self, year: year, calendar: calendar)
        func num(_ value: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value) }
        let reserve = max(0, tax.gigProfit) * min(max(setAsidePercent, 0), 100) / 100.0
        let rows: [[String]] = [
            ["Tax Year", "Category", "CRA Line / Form", "Amount", "Notes"],
            ["\(year)", "Employment Income (T4)", "Line 10100", num(tax.jobPay), "Gross employment pay"],
            ["\(year)", "Income Tax / CPP / EI Deducted", "Line 43700", num(tax.takenOff), "Withheld at source"],
            ["\(year)", "Self-Employed Gross Revenue", "Form T2125", num(tax.gigPay), "Gig & freelance revenue"],
            ["\(year)", "Motor Vehicle Business Claim", "Form T2125 Chart A", num(tax.carClaim), tax.carShare.map { String(format: "%.0f%% business km", $0 * 100) } ?? "Add total annual km"],
            ["\(year)", "Other Business Work Costs", "Form T2125", num(tax.otherWorkCosts), "Prorated by work %"],
            ["\(year)", "Net Self-Employed Profit", "Form T2125 Net", num(tax.gigProfit), "Estimated tax reserve \(Int(setAsidePercent))%: \(num(reserve))"],
            ["\(year)", "Eligible Medical Expense Claim", "Line 33099", num(tax.healthClaim), "After 3% / annual ceiling"],
            ["\(year)", "Eligible Tuition Fees", "Schedule 11 / T2202", num(tax.tuition), "Official school slip"],
            ["\(year)", "Student Loan Interest", "Line 31900", num(tax.loanInterest), "Government student loans"],
            ["\(year)", "Official Charitable Donations", "Line 34900", num(tax.donations), "Official charity receipts only"],
            ["\(year)", "Estimated Refund / Balance Owing", "CRA T1 Estimator", num(TaxRefundEstimator.estimate(log: self, year: year).netRefundOrOwing), TaxProvince.from(code: provinceCode).displayName]
        ]
        let csv = rows.map { cols in
            cols.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",")
        }.joined(separator: "\r\n") + "\r\n"
        return TaxSummaryCSVExport(year: year, csv: csv)
    }
}


// MARK: - Official Tax Slips, OCR Parser & Full Tax Refund Estimator

enum TaxSlipType: String, Codable, CaseIterable, Identifiable, Sendable {
    case t4 = "T4 (Employment)"
    case t1 = "T1 / NOA (Prior Return)"
    case t4a = "T4A (Self-Employed / Pension)"
    case t4e = "T4E (EI Benefits)"
    case t4rsp = "T4RSP (RRSP Withdrawal)"
    case t4fhsa = "T4FHSA (FHSA)"
    case t5 = "T5 (Investment Income)"
    case t3 = "T3 (Trust / ETF)"
    case t5007 = "T5007 (Benefits)"
    case t5008 = "T5008 (Securities)"
    case t2202 = "T2202 (Tuition)"
    case rl1 = "RL-1 (Québec)"
    case rrspReceipt = "RRSP Contribution"
    case fhsaReceipt = "FHSA Contribution"
    case w2 = "W-2 (US Employment)"
    case form1099 = "1099 (US Gig / Div)"
    case otherSlip = "Other Tax Slip"

    var id: String { rawValue }

    var shortCode: String {
        switch self {
        case .t4: "T4"
        case .t1: "T1"
        case .t4a: "T4A"
        case .t4e: "T4E"
        case .t4rsp: "T4RSP"
        case .t4fhsa: "T4FHSA"
        case .t5: "T5"
        case .t3: "T3"
        case .t5007: "T5007"
        case .t5008: "T5008"
        case .t2202: "T2202"
        case .rl1: "RL-1"
        case .rrspReceipt: "RRSP"
        case .fhsaReceipt: "FHSA"
        case .w2: "W-2"
        case .form1099: "1099"
        case .otherSlip: "Slip"
        }
    }

    var title: String { rawValue }

    var icon: String {
        switch self {
        case .t4, .w2, .rl1: "briefcase.fill"
        case .t1: "doc.text.magnifyingglass"
        case .t4a, .t4e, .form1099: "dollarsign.arrow.circlepath"
        case .t4rsp, .t4fhsa, .rrspReceipt, .fhsaReceipt: "building.columns.fill"
        case .t5, .t3, .t5008: "chart.line.uptrend.xyaxis"
        case .t5007: "cross.vial.fill"
        case .t2202: "graduationcap.fill"
        case .otherSlip: "doc.text.fill"
        }
    }
}

struct TaxDocumentRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var taxYear: Int = Calendar.current.component(.year, from: Date())
    var slipType: TaxSlipType = .t4
    var issuerName: String = ""
    var employmentIncome: Double = 0
    var taxDeducted: Double = 0
    var cppPaid: Double = 0
    var eiPaid: Double = 0
    var selfEmployedOrOtherIncome: Double = 0
    var investmentIncome: Double = 0
    var eligibleDividends: Double = 0
    var capitalGains: Double = 0
    var socialAssistanceT5007: Double = 0
    var tuitionAmount: Double = 0
    var fullTimeMonths: Int = 0
    var partTimeMonths: Int = 0
    var rrspOrFhsaDeduction: Double = 0
    var unionDues: Double = 0
    var carryforwardTuition: Double = 0
    var docLockerId: UUID? = nil
    var notes: String = ""
    var importedAt: Date = Date()

    var primaryReportedAmount: Double {
        let total = employmentIncome + selfEmployedOrOtherIncome + investmentIncome + eligibleDividends + capitalGains + socialAssistanceT5007 + tuitionAmount + rrspOrFhsaDeduction + carryforwardTuition
        return total > 0 ? total : taxDeducted
    }

    func converted(_ convert: (Double) -> Double) -> TaxDocumentRecord {
        var copy = self
        copy.employmentIncome = convert(employmentIncome)
        copy.taxDeducted = convert(taxDeducted)
        copy.cppPaid = convert(cppPaid)
        copy.eiPaid = convert(eiPaid)
        copy.selfEmployedOrOtherIncome = convert(selfEmployedOrOtherIncome)
        copy.investmentIncome = convert(investmentIncome)
        copy.eligibleDividends = convert(eligibleDividends)
        copy.capitalGains = convert(capitalGains)
        copy.socialAssistanceT5007 = convert(socialAssistanceT5007)
        copy.tuitionAmount = convert(tuitionAmount)
        copy.rrspOrFhsaDeduction = convert(rrspOrFhsaDeduction)
        copy.unionDues = convert(unionDues)
        copy.carryforwardTuition = convert(carryforwardTuition)
        return copy
    }
}

enum TaxProvince: String, Codable, CaseIterable, Identifiable, Sendable {
    case on = "ON", ab = "AB", bc = "BC", qc = "QC", mb = "MB", sk = "SK"
    case ns = "NS", nb = "NB", nl = "NL", pe = "PE", nt = "NT", nu = "NU", yt = "YT", us = "US"

    var id: String { rawValue }

    static func from(code: String?) -> TaxProvince {
        guard let code, let found = TaxProvince(rawValue: code.uppercased()) else { return .on }
        return found
    }

    var displayName: String {
        switch self {
        case .on: "Ontario (ON)"
        case .ab: "Alberta (AB)"
        case .bc: "British Columbia (BC)"
        case .qc: "Québec (QC)"
        case .mb: "Manitoba (MB)"
        case .sk: "Saskatchewan (SK)"
        case .ns: "Nova Scotia (NS)"
        case .nb: "New Brunswick (NB)"
        case .nl: "Newfoundland & Lab. (NL)"
        case .pe: "Prince Edward Island (PE)"
        case .nt: "Northwest Territories (NT)"
        case .nu: "Nunavut (NU)"
        case .yt: "Yukon (YT)"
        case .us: "United States (Federal)"
        }
    }

    var basicPersonalAmount: Double {
        switch self {
        case .on: 12_747
        case .ab: 22_323
        case .bc: 12_932
        case .qc: 18_571
        case .mb: 15_780
        case .sk: 19_491
        case .ns: 11_744
        case .nb: 13_396
        case .nl: 11_067
        case .pe: 14_650
        case .nt: 17_842
        case .nu: 19_274
        case .yt: 16_129
        case .us: 15_000
        }
    }

    var lowestBracketRate: Double {
        brackets.first?.rate ?? 0.0505
    }

    var brackets: [(upTo: Double, rate: Double)] {
        switch self {
        case .on:
            [(52_886, 0.0505), (105_775, 0.0915), (150_000, 0.1116), (220_000, 0.1216), (.infinity, 0.1316)]
        case .ab:
            [(60_000, 0.08), (151_234, 0.10), (181_481, 0.12), (241_974, 0.13), (362_961, 0.14), (.infinity, 0.15)]
        case .bc:
            [(49_279, 0.0506), (98_560, 0.077), (113_158, 0.105), (137_407, 0.1229), (186_306, 0.147), (259_829, 0.168), (.infinity, 0.205)]
        case .qc:
            [(53_255, 0.14), (106_495, 0.19), (129_590, 0.24), (.infinity, 0.2575)]
        case .mb:
            [(47_000, 0.108), (100_000, 0.1275), (.infinity, 0.174)]
        case .sk:
            [(53_463, 0.105), (152_750, 0.125), (.infinity, 0.145)]
        case .ns:
            [(30_507, 0.0879), (61_015, 0.1495), (95_883, 0.1667), (154_650, 0.175), (.infinity, 0.21)]
        case .nb:
            [(51_306, 0.094), (102_614, 0.14), (190_060, 0.16), (.infinity, 0.195)]
        case .nl:
            [(44_192, 0.087), (88_382, 0.145), (157_792, 0.158), (220_910, 0.178), (282_214, 0.198), (.infinity, 0.218)]
        case .pe:
            [(33_328, 0.095), (64_656, 0.1347), (105_000, 0.166), (140_000, 0.1762), (.infinity, 0.19)]
        case .nt:
            [(51_964, 0.059), (103_930, 0.086), (168_967, 0.122), (.infinity, 0.1405)]
        case .nu:
            [(54_707, 0.04), (109_413, 0.07), (177_881, 0.09), (.infinity, 0.115)]
        case .yt:
            [(57_375, 0.064), (114_750, 0.09), (177_882, 0.109), (500_000, 0.128), (.infinity, 0.15)]
        case .us:
            [(.infinity, 0.0)]
        }
    }
}

struct TaxRefundEstimate: Equatable, Sendable {
    let year: Int
    let province: TaxProvince
    let grossIncome: Double
    let deductions: Double
    let taxableIncome: Double
    let federalTax: Double
    let provincialTax: Double
    let selfEmployedCpp: Double
    let totalCreditsApplied: Double
    let totalTaxLiability: Double
    let totalTaxAlreadyPaid: Double
    /// Positive means estimated refund; negative means balance owing.
    let netRefundOrOwing: Double
    let slipCount: Int
    let effectiveTaxRate: Double

    var isRefund: Bool { netRefundOrOwing >= 0 }
}

enum TaxDocumentParser {
    static func parse(
        text: String,
        defaultYear: Int = Calendar.current.component(.year, from: Date()),
        suggestedTitle: String = ""
    ) -> TaxDocumentRecord {
        let lower = text.lowercased()
        let detectedType = detectType(lower: lower, titleLower: suggestedTitle.lowercased())
        let detectedYear = extractYear(from: text) ?? defaultYear
        let issuer = extractIssuer(from: text, fallback: suggestedTitle, type: detectedType)

        var doc = TaxDocumentRecord(
            taxYear: detectedYear,
            slipType: detectedType,
            issuerName: issuer
        )

        func boxAmount(_ patterns: [String]) -> Double {
            for pat in patterns {
                if let val = firstCurrency(matching: pat, in: text) {
                    return val
                }
            }
            return 0
        }

        doc.taxDeducted = boxAmount([
            #"(?:box|case|line)\s*(?:22|43700|2)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
            #"income tax deducted[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
            #"imp[oô]t sur le revenu retenu[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
        ])
        doc.cppPaid = boxAmount([
            #"(?:box|case)\s*(?:16|17)\b[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,10}(?:\.[0-9]{1,2})?)"#,
            #"employee'?s cpp contributions[^0-9\n\r$]{0,28}\$?\s*([0-9][0-9,]{0,10}(?:\.[0-9]{1,2})?)"#
        ])
        doc.eiPaid = boxAmount([
            #"(?:box|case)\s*18\b[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,10}(?:\.[0-9]{1,2})?)"#,
            #"employee'?s ei premiums[^0-9\n\r$]{0,28}\$?\s*([0-9][0-9,]{0,10}(?:\.[0-9]{1,2})?)"#
        ])
        doc.unionDues = boxAmount([
            #"(?:box|case)\s*44\b[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,10}(?:\.[0-9]{1,2})?)"#,
            #"union dues[^0-9\n\r$]{0,28}\$?\s*([0-9][0-9,]{0,10}(?:\.[0-9]{1,2})?)"#
        ])

        switch detectedType {
        case .t4, .w2, .rl1:
            doc.employmentIncome = boxAmount([
                #"(?:box|case|line)\s*(?:14|10100|1|A)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"employment income[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"wages,? tips,? other[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
        case .t4a, .t4e, .t4rsp, .t4fhsa, .form1099:
            doc.selfEmployedOrOtherIncome = boxAmount([
                #"(?:box|case)\s*(?:20|48|14|24|16|7|1)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"(?:fees for services|self-?employed commissions|total benefits paid|nonemployee compensation)[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
        case .t5, .t3:
            doc.investmentIncome = boxAmount([
                #"(?:box|case)\s*(?:13|26|18)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"(?:interest from canadian sources|other income)[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
            doc.eligibleDividends = boxAmount([
                #"(?:box|case)\s*(?:24|25|49)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"eligible dividends[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
        case .t5008:
            let proceeds = boxAmount([
                #"(?:box|case)\s*21\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"proceeds of disposition[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
            let costBasis = boxAmount([
                #"(?:box|case)\s*20\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"(?:cost or book value|adjusted cost base)[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
            doc.capitalGains = max(0, proceeds - costBasis)
        case .t5007:
            doc.socialAssistanceT5007 = boxAmount([
                #"(?:box|case)\s*(?:10|11)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"(?:workers'? compensation|social assistance)[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
        case .t2202:
            doc.tuitionAmount = boxAmount([
                #"(?:box|case)\s*(?:A|26)\b[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#,
                #"eligible tuition fees[^0-9\n\r$]{0,32}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
            let ft = Int(boxAmount([#"(?:box|case)\s*C\b[^0-9\n\r]{0,24}([0-9]{1,2})"#]))
            let pt = Int(boxAmount([#"(?:box|case)\s*B\b[^0-9\n\r]{0,24}([0-9]{1,2})"#]))
            doc.fullTimeMonths = min(12, max(0, ft))
            doc.partTimeMonths = min(12, max(0, pt))
        case .rrspReceipt, .fhsaReceipt:
            doc.rrspOrFhsaDeduction = boxAmount([
                #"(?:total contribution|receipt amount|rrsp|fhsa|line\s*20800|line\s*20660)[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
        case .t1:
            doc.employmentIncome = boxAmount([
                #"(?:line\s*15000|total income|line\s*10100)[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
            doc.rrspOrFhsaDeduction = boxAmount([
                #"(?:line\s*20800|rrsp deduction|line\s*20660)[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
            doc.carryforwardTuition = boxAmount([
                #"(?:unused tuition|tuition carryforward|federal tuition amount available)[^0-9\n\r$]{0,36}\$?\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#
            ])
        case .otherSlip:
            doc.selfEmployedOrOtherIncome = firstLargestDollar(in: text)
        }

        // Smart fallback if main box missed a dollar amount
        if doc.primaryReportedAmount == 0 {
            let largest = firstLargestDollar(in: text)
            if largest > 0 {
                switch detectedType {
                case .t4, .w2, .rl1, .t1: doc.employmentIncome = largest
                case .t2202: doc.tuitionAmount = largest
                case .t5007: doc.socialAssistanceT5007 = largest
                case .rrspReceipt, .fhsaReceipt: doc.rrspOrFhsaDeduction = largest
                case .t5, .t3: doc.investmentIncome = largest
                case .t5008: doc.capitalGains = largest
                default: doc.selfEmployedOrOtherIncome = largest
                }
            }
        }

        return doc
    }

    private static func detectType(lower: String, titleLower: String) -> TaxSlipType {
        let joined = titleLower + " " + lower
        if joined.contains("t2202") || joined.contains("tuition and enrolment") { return .t2202 }
        if joined.contains("t5008") || joined.contains("securities transactions") { return .t5008 }
        if joined.contains("t5007") || joined.contains("statement of benefits") { return .t5007 }
        if joined.contains("t4fhsa") || joined.contains("first home savings") { return joined.contains("receipt") || joined.contains("contribution") ? .fhsaReceipt : .t4fhsa }
        if joined.contains("t4rsp") { return .t4rsp }
        if joined.contains("t4e") || joined.contains("employment insurance") { return .t4e }
        if joined.contains("t4a") || joined.contains("fees for services") { return .t4a }
        if joined.contains("rl-1") || joined.contains("relevé 1") || joined.contains("releve 1") { return .rl1 }
        if joined.contains("t4") || joined.contains("statement of remuneration paid") { return .t4 }
        if joined.contains("t5") || joined.contains("statement of investment income") { return .t5 }
        if joined.contains("t3") || joined.contains("trust income") { return .t3 }
        if joined.contains("rrsp") && (joined.contains("contribution") || joined.contains("receipt")) { return .rrspReceipt }
        if joined.contains("fhsa") && (joined.contains("contribution") || joined.contains("receipt")) { return .fhsaReceipt }
        if joined.contains("notice of assessment") || joined.contains("t1 general") || joined.contains("line 15000") { return .t1 }
        if joined.contains("w-2") || joined.contains("w2") { return .w2 }
        if joined.contains("1099") { return .form1099 }
        return .otherSlip
    }

    private static func extractYear(from text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"\b(202[0-9]|2030)\b"#) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range(at: 1), in: text),
              let y = Int(text[r]) else { return nil }
        return y
    }

    private static func extractIssuer(from text: String, fallback: String, type: TaxSlipType) -> String {
        let trimmedFallback = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedFallback.isEmpty, trimmedFallback.count <= 48 { return trimmedFallback }
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 && !$0.lowercased().contains("protected") && !$0.lowercased().contains("statement of") }
        return lines.first.map { String($0.prefix(40)) } ?? type.shortCode
    }

    private static func firstCurrency(matching pattern: String, in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1,
              let capRange = Range(match.range(at: 1), in: text) else { return nil }
        let clean = text[capRange].replacingOccurrences(of: ",", with: "")
        return Double(clean)
    }

    private static func firstLargestDollar(in text: String) -> Double {
        guard let regex = try? NSRegularExpression(pattern: #"\$\s*([0-9][0-9,]{0,12}(?:\.[0-9]{1,2})?)"#) else { return 0 }
        let range = NSRange(text.startIndex..., in: text)
        let vals: [Double] = regex.matches(in: text, range: range).compactMap { m in
            guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
            let val = Double(text[r].replacingOccurrences(of: ",", with: "")) ?? 0
            return val <= 5_000_000 ? val : nil
        }
        return vals.max() ?? 0
    }
}

enum TaxRefundEstimator {
    static let federalBrackets2025: [(upTo: Double, rate: Double)] = [
        (57_375, 0.145),
        (114_750, 0.205),
        (177_882, 0.26),
        (253_414, 0.29),
        (.infinity, 0.33)
    ]

    static let usBrackets2025: [(upTo: Double, rate: Double)] = [
        (11_925, 0.10),
        (48_475, 0.12),
        (103_350, 0.22),
        (197_300, 0.24),
        (250_525, 0.32),
        (626_350, 0.35),
        (.infinity, 0.37)
    ]

    static func progressiveTax(income: Double, brackets: [(upTo: Double, rate: Double)]) -> Double {
        guard income > 0 else { return 0 }
        var remaining = income
        var prevCeiling = 0.0
        var total = 0.0
        for bracket in brackets {
            let span = bracket.upTo == .infinity ? remaining : max(0, min(income, bracket.upTo) - prevCeiling)
            total += span * bracket.rate
            remaining -= span
            prevCeiling = bracket.upTo
            if remaining <= 0 { break }
        }
        return total
    }

    static func estimate(log: WorkLog, year: Int, province: TaxProvince? = nil, calendar: Calendar = .current) -> TaxRefundEstimate {
        let taxYear = TaxYear(log, year: year, calendar: calendar)
        let resolvedProvince = province ?? TaxProvince.from(code: log.provinceCode)
        let yearSlips = (log.taxDocuments ?? []).filter { $0.taxYear == year }
        // Also carry forward unused tuition from prior-year T1/NOA slips
        let priorCarryforwardTuition = (log.taxDocuments ?? [])
            .filter { $0.taxYear < year && $0.slipType == .t1 }
            .reduce(0.0) { $0 + $1.carryforwardTuition }

        let slipEmployment = yearSlips.reduce(0.0) { $0 + $1.employmentIncome }
        let slipWithheld = yearSlips.reduce(0.0) { $0 + $1.taxDeducted }
        let slipCpp = yearSlips.reduce(0.0) { $0 + $1.cppPaid }
        let slipEi = yearSlips.reduce(0.0) { $0 + $1.eiPaid }
        let slipOtherIncome = yearSlips.reduce(0.0) { $0 + $1.selfEmployedOrOtherIncome }
        let slipInterest = yearSlips.reduce(0.0) { $0 + $1.investmentIncome }
        let slipDividends = yearSlips.reduce(0.0) { $0 + $1.eligibleDividends }
        let slipCapGains = yearSlips.reduce(0.0) { $0 + $1.capitalGains }
        let slipT5007 = yearSlips.reduce(0.0) { $0 + $1.socialAssistanceT5007 }
        let slipTuition = yearSlips.reduce(0.0) { $0 + $1.tuitionAmount } + priorCarryforwardTuition
        let slipRrsp = yearSlips.reduce(0.0) { $0 + $1.rrspOrFhsaDeduction }
        let slipUnionDues = yearSlips.reduce(0.0) { $0 + $1.unionDues }

        let employmentIncome = max(taxYear.jobPay, slipEmployment)
        let netGigProfit = max(0, taxYear.gigProfit) + slipOtherIncome
        let taxableCapGains = slipCapGains * 0.50
        let dividendGrossUp = resolvedProvince == .us ? slipDividends : slipDividends * 1.38
        let grossIncome = employmentIncome + netGigProfit + slipInterest + dividendGrossUp + taxableCapGains + slipT5007

        // Self-employed CPP contribution & 50% employer portion deduction
        let cppPensionableGig = max(0, min(netGigProfit, 71_300) - 3_500)
        let selfEmployedCpp = resolvedProvince == .us ? netGigProfit * 0.1413 : cppPensionableGig * 0.119
        let selfEmployedCppDeduction = selfEmployedCpp * 0.50

        let totalDeductions = slipRrsp + slipUnionDues + selfEmployedCppDeduction + (resolvedProvince == .us ? resolvedProvince.basicPersonalAmount : slipT5007)
        let taxableIncome = max(0, grossIncome - totalDeductions)

        if resolvedProvince == .us {
            let fedTax = progressiveTax(income: taxableIncome, brackets: usBrackets2025)
            let liability = max(0, fedTax) + selfEmployedCpp
            let paid = max(taxYear.takenOff, slipWithheld)
            let net = paid - liability
            return TaxRefundEstimate(
                year: year,
                province: resolvedProvince,
                grossIncome: grossIncome,
                deductions: totalDeductions,
                taxableIncome: taxableIncome,
                federalTax: fedTax,
                provincialTax: 0,
                selfEmployedCpp: selfEmployedCpp,
                totalCreditsApplied: resolvedProvince.basicPersonalAmount,
                totalTaxLiability: liability,
                totalTaxAlreadyPaid: paid,
                netRefundOrOwing: net,
                slipCount: yearSlips.count,
                effectiveTaxRate: grossIncome > 0 ? (liability / grossIncome) : 0
            )
        }

        // Canadian Federal Tax + Credits
        let fedBPA = 16_129.0
        let fedLowRate = 0.145
        let cea = employmentIncome > 0 ? min(1_471.0, employmentIncome) : 0
        let cppCreditBase = min(4_034.0, slipCpp > 0 ? slipCpp : min(employmentIncome, 67_800) * 0.0595) + (selfEmployedCpp * 0.50)
        let eiCreditBase = min(1_077.0, slipEi > 0 ? slipEi : min(employmentIncome, 65_700) * 0.0164)
        let totalTuition = max(taxYear.tuition, slipTuition)
        let medicalClaim = taxYear.healthClaim
        let loanInterest = taxYear.loanInterest
        let donationCreditFed = taxYear.donations <= 200
            ? taxYear.donations * fedLowRate
            : (200 * fedLowRate) + ((taxYear.donations - 200) * 0.29)

        let fedCreditAmount = (fedBPA + cea + cppCreditBase + eiCreditBase + totalTuition + medicalClaim + loanInterest) * fedLowRate
            + donationCreditFed
            + (dividendGrossUp * 0.1502)

        let fedGrossTax = progressiveTax(income: taxableIncome, brackets: federalBrackets2025)
        let fedNetTax = max(0, fedGrossTax - fedCreditAmount)

        // Provincial Tax + Credits
        let provGrossTax = progressiveTax(income: taxableIncome, brackets: resolvedProvince.brackets)
        let provLowRate = resolvedProvince.lowestBracketRate
        let provCreditAmount = (resolvedProvince.basicPersonalAmount + cppCreditBase + eiCreditBase + totalTuition + medicalClaim + loanInterest) * provLowRate
            + (taxYear.donations * provLowRate)
            + (dividendGrossUp * 0.095)
        let provNetTax = max(0, provGrossTax - provCreditAmount)

        // Quebec Abatement (-16.5% of federal tax)
        let adjustedFedTax = resolvedProvince == .qc ? fedNetTax * 0.835 : fedNetTax
        let liability = adjustedFedTax + provNetTax + selfEmployedCpp
        let paid = max(taxYear.takenOff, slipWithheld)
        let net = paid - liability

        return TaxRefundEstimate(
            year: year,
            province: resolvedProvince,
            grossIncome: grossIncome,
            deductions: totalDeductions,
            taxableIncome: taxableIncome,
            federalTax: adjustedFedTax,
            provincialTax: provNetTax,
            selfEmployedCpp: selfEmployedCpp,
            totalCreditsApplied: fedCreditAmount + provCreditAmount,
            totalTaxLiability: liability,
            totalTaxAlreadyPaid: paid,
            netRefundOrOwing: net,
            slipCount: yearSlips.count,
            effectiveTaxRate: grossIncome > 0 ? (liability / grossIncome) : 0
        )
    }
}
