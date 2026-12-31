import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// Pay from every job, the driving log, receipts, tax slips & full refund estimator.
struct WorkTaxesView: View {
    private enum Tab: String, CaseIterable {
        case pay = "Pay"
        case costs = "Receipts"
        case slips = "Tax Docs"
        case summary = "Taxes"
    }

    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var docLocker = EncryptedDocLocker.shared

    @State private var tab = Tab.pay
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var editingJob: WorkJob?
    @State private var editingPay: PayEntry?
    @State private var editingCost: TaxCost?
    @State private var editingSlip: TaxDocumentRecord?
    @State private var totalKilometres = ""

    @State private var showingCameraScanner = false
    @State private var showingFileImporter = false
    @State private var showingPasteAndLockerSheet = false
    @State private var isParsingSlip = false
    @State private var importError: String?

    private var log: WorkLog { store.growth.workLog }
    private var numbers: TaxYear { TaxYear(log, year: year) }
    private var province: TaxProvince { TaxProvince.from(code: log.provinceCode) }
    private var estimate: TaxRefundEstimate { TaxRefundEstimator.estimate(log: log, year: year, province: province) }
    private var isCanadian: Bool { (store.activeProfile?.currency.code ?? "CAD") == "CAD" }

    private var years: [Int] {
        let calendar = Calendar.current
        let slipYears = (log.taxDocuments ?? []).map(\.taxYear)
        let used = (log.pay.map(\.date) + log.costs.map(\.date)).map { calendar.component(.year, from: $0) } + slipYears
        return Set(used + [calendar.component(.year, from: Date()), year]).sorted(by: >)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 16) {
                        Picker(store.l("Section"), selection: $tab) {
                            ForEach(Tab.allCases, id: \.self) { Text(store.l($0.rawValue)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)

                        if !store.isKidRestrictedMode && !store.isEmployeeRestrictedMode {
                            BuddyBudCompactBanner()
                                .padding(.horizontal)
                        }

                        switch tab {
                        case .pay: jobs; pay
                        case .costs: costs
                        case .slips: taxSlipsSection
                        case .summary: summary
                        }
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle(store.l("Work & Taxes"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }
                ToolbarItem(placement: .cancellationAction) {
                    Picker(store.l("Year"), selection: $year) {
                        ForEach(years, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } }
            }
        }
        .sheet(item: $editingJob) { JobEditor(job: $0).h2Sheet(store) }
        .sheet(item: $editingPay) { PayEditor(entry: $0).h2Sheet(store) }
        .sheet(item: $editingCost) { CostEditor(cost: $0).h2Sheet(store) }
        .sheet(item: $editingSlip) { TaxDocumentEditor(record: $0).h2Sheet(store) }
        .sheet(isPresented: $showingPasteAndLockerSheet) {
            TaxSlipPasteAndLockerSheet(year: year) { parsed in
                editingSlip = parsed
            }
            .h2Sheet(store)
        }
        #if canImport(VisionKit) && os(iOS)
        .fullScreenCover(isPresented: $showingCameraScanner) {
            DocumentCameraScannerView(
                onComplete: { pages in
                    showingCameraScanner = false
                    guard !pages.isEmpty else { return }
                    Task { await ingestScannedPages(pages) }
                },
                onCancel: { showingCameraScanner = false }
            )
            .ignoresSafeArea()
        }
        #endif
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.pdf, .image, .plainText],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            Task { await ingestImportedFile(url: url) }
        }
        .alert(store.l("Tax Docs"), isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button(store.l("OK"), role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "")
        }
        .onAppear(perform: showKilometres)
        .onChange(of: year) { showKilometres() }
    }

    private func showKilometres() {
        totalKilometres = log.totalKilometres[year].map(\.plainNumber) ?? ""
    }

    private func isInYear(_ date: Date) -> Bool { Calendar.current.component(.year, from: date) == year }

    // MARK: - Ingestion Pipelines

    private func ingestScannedPages(_ pages: [Data]) async {
        isParsingSlip = true
        defer { isParsingSlip = false }
        let ocr = await DocumentOCRPipeline.recognizeText(fromImagesData: pages)
        var parsed = TaxDocumentParser.parse(text: ocr, defaultYear: year, suggestedTitle: "Scanned Tax Slip")
        if let pdfData = DocumentOCRPipeline.buildPDF(fromImageDataList: pages),
           let saved = try? docLocker.saveDocument(
               title: "\(parsed.slipType.shortCode) \(parsed.taxYear) - \(parsed.issuerName)",
               category: .receipt,
               pdfData: pdfData,
               extractedText: ocr,
               pageCount: pages.count
           ) {
            parsed.docLockerId = saved.id
        }
        H2Haptic.success()
        editingSlip = parsed
    }

    private func ingestImportedFile(url: URL) async {
        isParsingSlip = true
        defer { isParsingSlip = false }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        guard let rawData = try? Data(contentsOf: url) else {
            importError = store.l("Could not read the selected file.")
            return
        }

        let baseTitle = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.lowercased()
        var extracted = ""
        var savedLockerId: UUID?

        if ext == "pdf" {
            let pdfInfo = DocumentOCRPipeline.extractText(fromPDFData: rawData)
            extracted = pdfInfo.text
            if let saved = try? docLocker.saveDocument(title: baseTitle, category: .receipt, pdfData: rawData, extractedText: extracted, pageCount: pdfInfo.pageCount) {
                savedLockerId = saved.id
            }
        } else if ["png", "jpg", "jpeg", "heic", "tiff"].contains(ext) {
            extracted = await DocumentOCRPipeline.recognizeText(fromImagesData: [rawData])
            if let pdfData = DocumentOCRPipeline.buildPDF(fromImageDataList: [rawData]),
               let saved = try? docLocker.saveDocument(title: baseTitle, category: .receipt, pdfData: pdfData, extractedText: extracted, pageCount: 1) {
                savedLockerId = saved.id
            }
        } else if let str = String(data: rawData, encoding: .utf8) {
            extracted = str
        }

        var parsed = TaxDocumentParser.parse(text: extracted, defaultYear: year, suggestedTitle: baseTitle)
        parsed.docLockerId = savedLockerId
        H2Haptic.success()
        editingSlip = parsed
    }

    // MARK: - Refund / Balance Owing Estimator Hero Card

    private var refundEstimatorCard: some View {
        let est = estimate
        let isRefund = est.isRefund
        let badgeTint: Color = isRefund ? .green : .orange

        return HalalCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.l(isRefund ? "Estimated Tax Refund" : "Estimated Balance Owing"))
                        .font(.system(.caption, design: .rounded, weight: .black))
                        .foregroundStyle(badgeTint)
                        .textCase(.uppercase)
                    Text(store.money(abs(est.netRefundOrOwing)))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(isRefund ? .green : .orange)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                Spacer()
                Menu {
                    ForEach(TaxProvince.allCases) { p in
                        Button {
                            store.growth.workLog.provinceCode = p.rawValue
                            H2Haptic.tap()
                        } label: {
                            HStack {
                                Text(p.displayName)
                                if p == province { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    Label(province.rawValue, systemImage: "mappin.circle.fill")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(store.activeAccent.primary.opacity(0.22), in: Capsule())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                }
            }

            Divider()

            VStack(spacing: 6) {
                line("Total income (slips & jobs)", est.grossIncome)
                line("Deductions (RRSP, FHSA, dues, costs)", -est.deductions)
                line("Taxable income", est.taxableIncome).fontWeight(.bold)
                line("Federal + Provincial tax", est.federalTax + est.provincialTax)
                if est.selfEmployedCpp > 0 {
                    line("Self-employed CPP", est.selfEmployedCpp)
                }
                line("Total tax already withheld", -est.totalTaxAlreadyPaid)
            }

            HStack {
                Text("\(est.slipCount) \(store.l(est.slipCount == 1 ? "tax slip" : "tax slips"))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(store.l("Effective rate")): \(String(format: "%.1f%%", est.effectiveTaxRate * 100))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: - Tax Docs & Slips Tab

    private var taxSlipsSection: some View {
        let slips = (log.taxDocuments ?? []).filter { $0.taxYear == year }.sorted { $0.importedAt > $1.importedAt }
        let priorT1 = (log.taxDocuments ?? []).filter { $0.taxYear < year && $0.slipType == .t1 }

        return VStack(spacing: 16) {
            refundEstimatorCard

            HalalCard {
                CardHeader("Add Tax Document", systemImage: "doc.viewfinder.fill") {
                    editingSlip = TaxDocumentRecord(taxYear: year, slipType: .t4)
                }
                Text(store.l("Upload or scan T4, T1, T4A, T4E, T5, T5007, T5008, T2202, RL-1, RRSP, FHSA, W-2 or 1099 slips to calculate your refund."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if isParsingSlip {
                    ProgressView(store.l("Scanning & reading slip boxes…"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    #if canImport(VisionKit) && os(iOS)
                    if DocumentCameraScannerView.isSupported {
                        Button { showingCameraScanner = true } label: {
                            Label(store.l("Scan Slip"), systemImage: "camera.viewfinder")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 42)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)
                    }
                    #endif

                    Button { showingFileImporter = true } label: {
                        Label(store.l("Import PDF / Photo"), systemImage: "doc.badge.plus")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)

                    Button { showingPasteAndLockerSheet = true } label: {
                        Label(store.l("Paste / Doc Locker"), systemImage: "lock.doc.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)

                    Button { editingSlip = TaxDocumentRecord(taxYear: year, slipType: .t4) } label: {
                        Label(store.l("Enter Manually"), systemImage: "square.and.pencil")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(.bordered)
                    .tint(store.activeAccent.inkHighlight)
                }
            }

            HalalCard {
                Text("\(year) \(store.l("Tax Slips"))").h2Heading()
                if slips.isEmpty {
                    Text(store.l("No slips added for this year yet. Scan a T4, T2202, T5007, or enter boxes manually above."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(slips) { slip in
                    Button { editingSlip = slip } label: {
                        let subtitle = [
                            slip.slipType.shortCode,
                            slip.taxDeducted > 0 ? "\(store.l("Tax paid")): \(store.money(slip.taxDeducted))" : nil,
                            slip.docLockerId != nil ? store.l("Encrypted PDF") : nil
                        ].compactMap { $0 }.joined(separator: " • ")
                        row(
                            slip.issuerName.isEmpty ? store.l(slip.slipType.title) : slip.issuerName,
                            subtitle,
                            slip.primaryReportedAmount,
                            icon: slip.slipType.icon
                        )
                    }
                    .buttonStyle(.plain)
                }
                if !priorT1.isEmpty {
                    Divider()
                    Text(store.l("Prior T1 Carryforwards Applied"))
                        .font(.caption.bold())
                        .foregroundStyle(store.activeAccent.inkHighlight)
                    ForEach(priorT1) { t1 in
                        Button { editingSlip = t1 } label: {
                            row("T1 (\(t1.taxYear))", store.l("Unused tuition carryforward"), t1.carryforwardTuition, icon: t1.slipType.icon)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Pay

    private var jobs: some View {
        HalalCard {
            CardHeader("Jobs", systemImage: "briefcase.fill") { editingJob = WorkJob(name: "") }
            if log.jobs.isEmpty {
                Text(store.l("Add where you work, such as a store or DoorDash. Then log your shifts, paycheques or dashes."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(log.jobs) { job in
                Button { editingJob = job } label: {
                    row(job.name, store.l(job.isSelfEmployed ? "Self-employed" : "Employee"), nil, icon: job.isSelfEmployed ? "car.fill" : "building.2.fill")
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var pay: some View {
        if let first = log.jobs.first {
            HalalCard {
                CardHeader("Pay", systemImage: "banknote.fill") {
                    let latest = log.pay.max { $0.date < $1.date }?.jobID
                    editingPay = PayEntry(jobID: log.jobs.first { $0.id == latest }?.id ?? first.id)
                }
                HStack {
                    LabeledAmount("Earned", numbers.jobPay + numbers.gigPay)
                    LabeledAmount("Taken off", numbers.takenOff)
                }
                if let hourly = numbers.gigProfitPerHour {
                    Pair("Self-employed, per hour after costs", store.money(hourly)).font(.subheadline.bold()).foregroundStyle(.green)
                }
                let entries = log.pay.filter { isInYear($0.date) }.sorted { $0.date > $1.date }
                if entries.isEmpty {
                    Text(store.l("Nothing logged for this year yet.")).font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    let job = log.jobs.first { $0.id == entry.jobID }
                    Button { editingPay = entry } label: {
                        row(job?.name ?? store.l("Deleted job"), detail(entry), entry.earned - entry.takenOff, icon: "dollarsign.circle.fill")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func detail(_ entry: PayEntry) -> String {
        var parts = [entry.date.formatted(.dateTime.day().month(.abbreviated).locale(store.activeAppLocale))]
        if entry.hours > 0 { parts.append("\(entry.hours.plainNumber) \(store.l("h"))") }
        if entry.kilometres > 0 { parts.append("\(entry.kilometres.plainNumber) \(store.l("km"))") }
        return parts.joined(separator: " • ")
    }

    // MARK: - Receipts

    private var costs: some View {
        HalalCard {
            CardHeader("Receipts", systemImage: "doc.text.fill") {
                editingCost = TaxCost(kind: log.jobs.contains(where: \.isSelfEmployed) ? .gas : .medicine)
            }
            let entries = log.costs.filter { isInYear($0.date) }.sorted { $0.date > $1.date }
            if entries.isEmpty {
                Text(store.l("Log gas, car repairs, your phone plan, prescriptions, dentist visits, tuition and donations as you pay for them."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(entries) { cost in
                Button { editingCost = cost } label: {
                    row(store.l(cost.kind.title), [cost.date.formatted(.dateTime.day().month(.abbreviated).locale(store.activeAppLocale)), cost.note].filter { !$0.isEmpty }.joined(separator: " • "), cost.amount, icon: cost.kind.icon)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func row(_ title: String, _ detail: String, _ amount: Double?, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 26).foregroundStyle(store.activeAccent.inkHighlight)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let amount { Text(store.money(amount)).font(.subheadline.bold()) }
            Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
        }
        .foregroundStyle(H2Theme.primaryText)
        .contentShape(Rectangle())
    }

    // MARK: - Taxes

    @ViewBuilder private var summary: some View {
        let n = numbers
        refundEstimatorCard
        if log.jobs.contains(where: \.isSelfEmployed) || n.gigPay > 0 {
            HalalCard {
                Label(store.l("Self-employed work"), systemImage: "car.fill").font(.system(.title3, design: .rounded, weight: .heavy))
                line("Earned", n.gigPay)
                AmountRow("Total km your car drove this year", text: $totalKilometres)
                    .onChange(of: totalKilometres) { _, text in
                        let total = HalalMath.amount(text) ?? 0
                        guard total != log.totalKilometres[year] ?? 0 else { return }
                        store.growth.workLog.totalKilometres[year] = total > 0 ? total : nil
                    }
                if let share = n.carShare {
                    Pair("Driven for work", "\(n.workKilometres.plainNumber) \(store.l("km")) (\(share.formatted(.percent.precision(.fractionLength(0)))))").font(.subheadline)
                } else {
                    note("Take a photo of your odometer on January 1 and December 31. Car costs count once the total is in.")
                }
                line("Car costs, work share", -n.carClaim)
                line("Other work costs", -n.otherWorkCosts)
                Divider()
                line("Profit to report", n.gigProfit).fontWeight(.bold)
                Stepper(value: setAside, in: 0...50, step: 5) {
                    Pair("Put aside for tax", "\(store.money(max(0, n.gigProfit) * log.setAsidePercent / 100)) (\(Int(log.setAsidePercent))%)").font(.subheadline)
                }
                if isCanadian {
                    note("You report this on form T2125. No tax is taken off for you, so keep some aside.")
                    if n.gigPay >= TaxYear.salesTaxLimit * 0.7 {
                        note("Delivery drivers have to register for GST/HST after earning more than $30,000 over four calendar quarters. Driving passengers has no minimum.", color: .orange)
                    }
                }
            }
        }
        HalalCard {
            Label(store.l("Health costs"), systemImage: "cross.case.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            line("Paid by you", n.health)
            if isCanadian {
                line("Counts only above", n.healthThreshold)
                line("Could be claimed", n.healthClaim).fontWeight(.bold)
                note("The minimum is 3% of your net income or a yearly amount, whichever is lower. Here it's a rough guess from the pay you logged.")
            }
        }
        HalalCard {
            Label(store.l("Other"), systemImage: "graduationcap.fill").font(.system(.title3, design: .rounded, weight: .heavy))
            line("Tuition", n.tuition)
            line("Student loan interest", n.loanInterest)
            line("Donations with an official receipt", n.donations)
            line("Tax already taken off", n.takenOff)
        }
        HalalCard {
            Label(store.l("Tax-Season Readiness"), systemImage: "checklist.checked").font(.system(.title3, design: .rounded, weight: .heavy))
            readinessRow(title: "Work & pay logged for \(year)", done: !log.pay.filter { isInYear($0.date) }.isEmpty)
            readinessRow(title: "Official tax slips uploaded (T4, T2202, etc.)", done: !(log.taxDocuments ?? []).filter { $0.taxYear == year }.isEmpty)
            readinessRow(title: "Receipts & expenses organized", done: !log.costs.filter { isInYear($0.date) }.isEmpty || !store.growth.keptReceipts.isEmpty)
            if log.jobs.contains(where: \.isSelfEmployed) {
                readinessRow(title: "Annual odometer total recorded", done: n.carShare != nil)
            }
            readinessRow(title: "Accountant CSV pack ready", done: !log.isEmpty)
        }
        VStack(spacing: 10) {
            ShareLink(item: log.export(year: year), preview: SharePreview("BUDget taxes \(year)")) {
                Label(store.l("Share Full Ledger CSV"), systemImage: "tablecells.badge.ellipsis")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.activeAccent.primary)

            ShareLink(item: log.exportDeductionSummary(year: year), preview: SharePreview("BUDget tax deductions \(year)")) {
                Label(store.l("Share Deduction Summary CSV"), systemImage: "doc.badge.gearshape")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .tint(store.activeAccent.inkHighlight)
        }
        .padding(.horizontal)
        .disabled(log.isEmpty)
        note("A record to help you file, not tax advice. Keep your receipts for six years and check what applies to you with the CRA or a tax professional.")
            .padding(.horizontal, 24)
    }

    private func readinessRow(title: String, done: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(done ? .green : .orange)
            Text(store.l(title))
                .font(.subheadline)
                .foregroundStyle(done ? H2Theme.primaryText : .secondary)
            Spacer()
        }
    }

    private var setAside: Binding<Double> {
        Binding(get: { log.setAsidePercent }, set: { store.growth.workLog.setAsidePercent = $0 })
    }

    private func line(_ title: String, _ amount: Double) -> some View {
        HStack {
            Text(store.l(title))
            Spacer()
            Text(store.money(amount == 0 ? 0 : amount))
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String, color: Color = .secondary) -> some View {
        Text(store.l(text)).font(.caption).foregroundStyle(color)
    }
}

// MARK: - Paste / Encrypted Doc Locker Importer Sheet

private struct TaxSlipPasteAndLockerSheet: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var locker = EncryptedDocLocker.shared

    let year: Int
    var onParsed: (TaxDocumentRecord) -> Void

    @State private var pastedText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $pastedText)
                        .frame(minHeight: 130)
                        .font(.caption.monospaced())
                    Button {
                        let parsed = TaxDocumentParser.parse(text: pastedText, defaultYear: year)
                        dismiss()
                        onParsed(parsed)
                    } label: {
                        Label(store.l("Parse Pasted Tax Slip"), systemImage: "wand.and.stars")
                            .font(.subheadline.bold())
                    }
                    .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text(store.l("Paste Slip Text (CRA My Account, PDF copy, W-2)"))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if !locker.records.isEmpty {
                    Section {
                        ForEach(locker.records) { doc in
                            Button {
                                var parsed = TaxDocumentParser.parse(
                                    text: doc.extractedText,
                                    defaultYear: year,
                                    suggestedTitle: doc.title
                                )
                                parsed.docLockerId = doc.id
                                dismiss()
                                onParsed(parsed)
                            } label: {
                                HStack {
                                    Image(systemName: doc.category.icon)
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(doc.title).font(.subheadline.bold())
                                        Text(doc.extractedText.isEmpty ? store.l("Encrypted PDF") : doc.extractedText)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right.circle.fill")
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(store.l("Pick from Encrypted Doc Locker"))
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .navigationTitle(store.l("Import Tax Slip"))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } }
            }
        }
    }
}

// MARK: - Tax Document Editor

private struct TaxDocumentEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss

    @State var record: TaxDocumentRecord
    @State private var employmentText = ""
    @State private var taxDeductedText = ""
    @State private var cppText = ""
    @State private var eiText = ""
    @State private var otherIncomeText = ""
    @State private var investmentText = ""
    @State private var dividendsText = ""
    @State private var capGainsText = ""
    @State private var t5007Text = ""
    @State private var tuitionText = ""
    @State private var rrspText = ""
    @State private var unionText = ""
    @State private var carryTuitionText = ""

    private var exists: Bool {
        (store.growth.workLog.taxDocuments ?? []).contains { $0.id == record.id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.l("Slip Type"), selection: $record.slipType) {
                        ForEach(TaxSlipType.allCases) { slip in
                            Label(slip.rawValue, systemImage: slip.icon).tag(slip)
                        }
                    }
                    Stepper(value: $record.taxYear, in: 2018...2035) {
                        Pair("Tax Year", "\(record.taxYear)")
                    }
                    TextField(store.l("Employer / School / Issuer"), text: $record.issuerName)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section(store.l("Slip Boxes & Amounts")) {
                    if [.t4, .rl1, .w2, .t1, .otherSlip].contains(record.slipType) {
                        AmountRow("Box 14 / Employment Income", text: $employmentText)
                        AmountRow("Box 16 / CPP or QPP Paid", text: $cppText)
                        AmountRow("Box 18 / EI Premiums", text: $eiText)
                        AmountRow("Box 44 / Union Dues", text: $unionText)
                    }
                    if [.t4a, .t4e, .t4rsp, .t4fhsa, .form1099, .otherSlip].contains(record.slipType) {
                        AmountRow("Self-Employed / Benefits / Other (Box 20/48)", text: $otherIncomeText)
                    }
                    if [.t5, .t3, .otherSlip].contains(record.slipType) {
                        AmountRow("Interest & Investment Income", text: $investmentText)
                        AmountRow("Eligible Dividends (Box 24)", text: $dividendsText)
                    }
                    if [.t5008, .t3, .t1, .otherSlip].contains(record.slipType) {
                        AmountRow("Capital Gains / Net Disposition", text: $capGainsText)
                    }
                    if record.slipType == .t5007 || record.slipType == .otherSlip {
                        AmountRow("T5007 Benefits (Box 10 / 11)", text: $t5007Text)
                    }
                    if record.slipType == .t2202 || record.slipType == .otherSlip {
                        AmountRow("T2202 Eligible Tuition (Box A)", text: $tuitionText)
                        Stepper(value: $record.fullTimeMonths, in: 0...12) {
                            Pair("Full-time months (Box C)", "\(record.fullTimeMonths)")
                        }
                        Stepper(value: $record.partTimeMonths, in: 0...12) {
                            Pair("Part-time months (Box B)", "\(record.partTimeMonths)")
                        }
                    }
                    if [.rrspReceipt, .fhsaReceipt, .t1, .otherSlip].contains(record.slipType) {
                        AmountRow("RRSP / FHSA Deduction", text: $rrspText)
                    }
                    if record.slipType == .t1 {
                        AmountRow("Unused Tuition Carryforward", text: $carryTuitionText)
                    }
                    AmountRow("Box 22 / Income Tax Deducted", text: $taxDeductedText)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    TextField(store.l("Notes (optional)"), text: $record.notes)
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if exists {
                    Section {
                        Button(store.l("Delete Slip"), role: .destructive) {
                            var docs = store.growth.workLog.taxDocuments ?? []
                            docs.removeAll { $0.id == record.id }
                            store.growth.workLog.taxDocuments = docs.isEmpty ? nil : docs
                            dismiss()
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: record.slipType.shortCode, canSave: true) {
                save()
            }
        }
        .onAppear {
            if record.employmentIncome > 0 { employmentText = record.employmentIncome.plainNumber }
            if record.taxDeducted > 0 { taxDeductedText = record.taxDeducted.plainNumber }
            if record.cppPaid > 0 { cppText = record.cppPaid.plainNumber }
            if record.eiPaid > 0 { eiText = record.eiPaid.plainNumber }
            if record.selfEmployedOrOtherIncome > 0 { otherIncomeText = record.selfEmployedOrOtherIncome.plainNumber }
            if record.investmentIncome > 0 { investmentText = record.investmentIncome.plainNumber }
            if record.eligibleDividends > 0 { dividendsText = record.eligibleDividends.plainNumber }
            if record.capitalGains > 0 { capGainsText = record.capitalGains.plainNumber }
            if record.socialAssistanceT5007 > 0 { t5007Text = record.socialAssistanceT5007.plainNumber }
            if record.tuitionAmount > 0 { tuitionText = record.tuitionAmount.plainNumber }
            if record.rrspOrFhsaDeduction > 0 { rrspText = record.rrspOrFhsaDeduction.plainNumber }
            if record.unionDues > 0 { unionText = record.unionDues.plainNumber }
            if record.carryforwardTuition > 0 { carryTuitionText = record.carryforwardTuition.plainNumber }
        }
    }

    private func save() {
        record.issuerName = record.issuerName.trimmingCharacters(in: .whitespacesAndNewlines)
        record.notes = record.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        record.employmentIncome = max(0, HalalMath.amount(employmentText) ?? 0)
        record.taxDeducted = max(0, HalalMath.amount(taxDeductedText) ?? 0)
        record.cppPaid = max(0, HalalMath.amount(cppText) ?? 0)
        record.eiPaid = max(0, HalalMath.amount(eiText) ?? 0)
        record.selfEmployedOrOtherIncome = max(0, HalalMath.amount(otherIncomeText) ?? 0)
        record.investmentIncome = max(0, HalalMath.amount(investmentText) ?? 0)
        record.eligibleDividends = max(0, HalalMath.amount(dividendsText) ?? 0)
        record.capitalGains = max(0, HalalMath.amount(capGainsText) ?? 0)
        record.socialAssistanceT5007 = max(0, HalalMath.amount(t5007Text) ?? 0)
        record.tuitionAmount = max(0, HalalMath.amount(tuitionText) ?? 0)
        record.rrspOrFhsaDeduction = max(0, HalalMath.amount(rrspText) ?? 0)
        record.unionDues = max(0, HalalMath.amount(unionText) ?? 0)
        record.carryforwardTuition = max(0, HalalMath.amount(carryTuitionText) ?? 0)

        var log = store.growth.workLog
        var docs = log.taxDocuments ?? []
        if let idx = docs.firstIndex(where: { $0.id == record.id }) {
            docs[idx] = record
        } else {
            docs.insert(record, at: 0)
        }
        log.taxDocuments = docs
        store.growth.workLog = log
        H2Haptic.success()
        dismiss()
    }
}

// MARK: - Editors

private struct JobEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var job: WorkJob
    @State private var rate = ""

    private var exists: Bool { store.growth.workLog.jobs.contains { $0.id == job.id } }
    private var isUsed: Bool { store.growth.workLog.pay.contains { $0.jobID == job.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(store.l("Name, such as DoorDash"), text: $job.name)
                    Picker(store.l("Type"), selection: $job.isSelfEmployed) {
                        Text(store.l("Employee")).tag(false)
                        Text(store.l("Self-employed")).tag(true)
                    }
                    if !job.isSelfEmployed { AmountRow("Hourly pay (optional)", text: $rate) }
                } footer: {
                    Text(store.l(job.isSelfEmployed ? "Delivery apps and freelancing. No tax is taken off, and work costs can be claimed." : "You get a pay stub and a T4. Tax is taken off for you."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if exists {
                    Section {
                        Button(store.l("Delete job"), role: .destructive) {
                            store.growth.workLog.jobs.removeAll { $0.id == job.id }
                            dismiss()
                        }
                        .disabled(isUsed)
                    } footer: {
                        if isUsed { Text(store.l("Delete its pay entries first, so your tax numbers stay right.")) }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Job", canSave: !job.name.trimmingCharacters(in: .whitespaces).isEmpty) {
                job.name = job.name.trimmingCharacters(in: .whitespaces)
                job.hourlyRate = max(0, HalalMath.amount(rate) ?? 0)
                var log = store.growth.workLog
                if let index = log.jobs.firstIndex(where: { $0.id == job.id }) { log.jobs[index] = job } else { log.jobs.append(job) }
                store.growth.workLog = log
                dismiss()
            }
        }
        .onAppear { if job.hourlyRate > 0 { rate = job.hourlyRate.plainNumber } }
    }
}

private struct PayEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var entry: PayEntry
    @State private var hours = ""
    @State private var earned = ""
    @State private var takenOff = ""
    @State private var kilometres = ""
    @State private var addsToBudget = true

    private var log: WorkLog { store.growth.workLog }
    private var exists: Bool { log.pay.contains { $0.id == entry.id } }
    private var job: WorkJob? { log.jobs.first { $0.id == entry.jobID } }
    private var expected: Double { (HalalMath.amount(hours) ?? 0) * (job?.isSelfEmployed == false ? job?.hourlyRate ?? 0 : 0) }
    private var amount: Double { HalalMath.amount(earned) ?? expected }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.l("Job"), selection: $entry.jobID) {
                        ForEach(log.jobs) { Text($0.name).tag($0.id) }
                    }
                    DatePicker(store.l("Date"), selection: $entry.date, in: ...Date(), displayedComponents: .date)
                    AmountRow("Hours", text: $hours)
                    AmountRow(job?.isSelfEmployed == true ? "Earned, with tips" : "Pay before tax", text: $earned)
                    if job?.isSelfEmployed == true {
                        AmountRow("Km driven", text: $kilometres)
                        TextField(store.l("Where, such as Mississauga dinner dash"), text: $entry.note)
                    } else {
                        AmountRow("Tax, CPP & EI taken off", text: $takenOff)
                    }
                } footer: {
                    if earned.isEmpty, expected > 0 {
                        Pair("From your hourly pay:", store.money(expected))
                    } else if job?.isSelfEmployed == true {
                        Text(store.l("The CRA asks for the date, place, reason and km of each work trip."))
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if !exists {
                    Section {
                        Toggle(store.l("Also add it to my budget"), isOn: $addsToBudget)
                    } footer: {
                        Text(store.l("Turn this off if it's already there."))
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Button(store.l("Delete"), role: .destructive) {
                        store.growth.workLog.pay.removeAll { $0.id == entry.id }
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Pay", canSave: amount > 0) { save() }
        }
        .onAppear {
            guard exists else { return }
            earned = entry.earned.plainNumber
            if entry.hours > 0 { hours = entry.hours.plainNumber }
            if entry.takenOff > 0 { takenOff = entry.takenOff.plainNumber }
            if entry.kilometres > 0 { kilometres = entry.kilometres.plainNumber }
        }
    }

    private func save() {
        let isNew = !exists
        let isGig = job?.isSelfEmployed == true
        entry.earned = amount
        entry.hours = max(0, HalalMath.amount(hours) ?? 0)
        entry.takenOff = isGig ? 0 : min(max(0, HalalMath.amount(takenOff) ?? 0), amount)
        entry.kilometres = isGig ? max(0, HalalMath.amount(kilometres) ?? 0) : 0
        entry.note = isGig ? entry.note.trimmingCharacters(in: .whitespaces) : ""
        var log = log
        if let index = log.pay.firstIndex(where: { $0.id == entry.id }) { log.pay[index] = entry } else { log.pay.append(entry) }
        store.growth.workLog = log
        if isNew, addsToBudget {
            store.logFromWork(title: job?.name ?? store.l("Pay"), amount: entry.earned - entry.takenOff, type: .income, date: entry.date)
        }
        dismiss()
    }
}

struct CostEditor: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @State var cost: TaxCost
    @State private var amount = ""
    @State private var paidBack = ""
    @State private var addsToBudget = true

    private var exists: Bool { store.growth.workLog.costs.contains { $0.id == cost.id } }
    private var value: Double { HalalMath.amount(amount) ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.l("Type"), selection: $cost.kind) {
                        Section(store.l("Self-employed work")) { options { $0.isWork } }
                        Section(store.l("Personal taxes")) { options { !$0.isWork } }
                    }
                    DatePicker(store.l("Date"), selection: $cost.date, in: ...Date(), displayedComponents: .date)
                    AmountRow("Amount", text: $amount)
                    if cost.kind.group == .work, cost.kind != .parking {
                        Stepper(value: $cost.workPercent, in: 0...100, step: 5) {
                            Pair("Used for work", "\(Int(cost.workPercent))%").font(.subheadline)
                        }
                    }
                    if cost.kind.group == .health { AmountRow("Paid back by insurance", text: $paidBack) }
                    if cost.kind == .donation {
                        if Faith.islamic.isOn { Toggle(store.l("It was zakat"), isOn: Binding(get: { cost.isZakat ?? false }, set: { cost.isZakat = $0 })) }
                        Toggle(store.l("I have an official tax receipt"), isOn: Binding(get: { cost.isOfficial ?? false }, set: { cost.isOfficial = $0 }))
                    }
                    TextField(store.l(cost.kind == .donation ? "Charity (optional)" : "Note (optional)"), text: $cost.note)
                } footer: {
                    Text(store.l(cost.kind.tip))
                }
                .listRowBackground(H2Theme.obsidianSurface)
                if !exists {
                    Section {
                        Toggle(store.l("Also add it to my budget"), isOn: $addsToBudget)
                    } footer: {
                        Text(store.l("Turn this off if it's already there."))
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                } else {
                    Button(store.l("Delete"), role: .destructive) {
                        store.growth.workLog.costs.removeAll { $0.id == cost.id }
                        dismiss()
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }
            }
            .h2Editor(store, title: "Receipt", canSave: value > 0) { save() }
        }
        .onAppear {
            guard exists else { return }
            amount = cost.amount.plainNumber
            if cost.paidBack > 0 { paidBack = cost.paidBack.plainNumber }
        }
        .onChange(of: cost.kind) { _, kind in cost.workPercent = kind == .phone ? 50 : 100 }
    }

    private func options(_ isIncluded: (TaxCostKind) -> Bool) -> some View {
        ForEach(TaxCostKind.allCases.filter(isIncluded)) { Label(store.l($0.title), systemImage: $0.icon).tag($0) }
    }

    private func save() {
        let isNew = !exists
        cost.amount = value
        cost.paidBack = cost.kind.group == .health ? min(max(0, HalalMath.amount(paidBack) ?? 0), value) : 0
        cost.note = cost.note.trimmingCharacters(in: .whitespaces)
        var log = store.growth.workLog
        if let index = log.costs.firstIndex(where: { $0.id == cost.id }) { log.costs[index] = cost } else { log.costs.append(cost) }
        store.growth.workLog = log
        if isNew, addsToBudget {
            store.logFromWork(title: cost.note.isEmpty ? store.l(cost.kind.title) : cost.note, amount: cost.amount, type: .expense, date: cost.date)
        }
        dismiss()
    }
}

extension AppDataStore {
    /// Adds pay or a receipt to the budget too.
    func logFromWork(title: String, amount: Double, type: TransactionType, date: Date) {
        guard amount > 0, let category = suggestedCategory(forTitle: title) ?? categories.first else { return }
        addTransaction(AppTransaction(title: title, amount: amount, type: type, categoryId: category.id, date: date, notes: l("Added from Work & Taxes")))
    }
}
