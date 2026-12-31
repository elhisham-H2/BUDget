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

    var isEmpty: Bool { self == WorkLog() }

    func converted(_ convert: (Double) -> Double) -> WorkLog {
        var copy = self
        copy.jobs = jobs.map { var job = $0; job.hourlyRate = convert(job.hourlyRate); return job }
        copy.pay = pay.map { var entry = $0; entry.earned = convert(entry.earned); entry.takenOff = convert(entry.takenOff); return entry }
        copy.costs = costs.map { var cost = $0; cost.amount = convert(cost.amount); cost.paidBack = convert(cost.paidBack); return cost }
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
            ["\(year)", "Official Charitable Donations", "Line 34900", num(tax.donations), "Official charity receipts only"]
        ]
        let csv = rows.map { cols in
            cols.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",")
        }.joined(separator: "\r\n") + "\r\n"
        return TaxSummaryCSVExport(year: year, csv: csv)
    }
}
