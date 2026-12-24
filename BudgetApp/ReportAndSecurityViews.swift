import SwiftUI

// MARK: - Monthly PDF Report

/// Builds a branded Obsidian / Purple PDF of the month (net worth, cashflow, categories, bills,
/// subscriptions, splits and — for Business — VAT, invoices and claims) using ImageRenderer.
@MainActor
enum MonthlyReportExporter {
    static func makePDF(store: AppDataStore, month: Date = Date()) -> URL? {
        let report = MonthlyReportDocument(snapshot: .init(store: store, month: month))
        let renderer = ImageRenderer(content: report.frame(width: 612))
        renderer.proposedSize = ProposedViewSize(width: 612, height: nil)

        let monthSlug = month.formatted(.dateTime.year().month(.twoDigits))
        let name = (store.activeProfile?.displayName ?? "BUDget").replacingOccurrences(of: " ", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("BUDget-Report-\(name)-\(monthSlug).pdf")

        var didRender = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
            didRender = true
        }
        return didRender ? url : nil
    }
}

/// Plain value snapshot so the PDF view doesn't observe the live store while rendering.
struct MonthlyReportSnapshot {
    struct CategoryLine: Identifiable { let id = UUID(); let name: String; let spent: Double; let limit: Double; let colorHex: String }
    struct Line: Identifiable { let id = UUID(); let label: String; let value: String; var tint: Color = .white }

    let accountName: String
    let workspace: String
    let monthTitle: String
    let generatedAt: Date
    let accentHex: String
    let glowHex: String
    let localeIdentifier: String
    let income: Double
    let expenses: Double
    let assets: Double
    let liabilities: Double
    let categories: [CategoryLine]
    let bills: [Line]
    let subscriptions: [Line]
    let topMerchants: [Line]
    let owedToYou: Double
    let splitLines: [Line]
    let isBusiness: Bool
    let businessLines: [Line]

    init(store: AppDataStore, month: Date) {
        let calendar = Calendar.current
        let monthTx = store.transactions.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        let locale = store.activeLocaleIdentifier
        func money(_ value: Double) -> String { value.formattedCurrency(localeIdentifier: locale) }

        accountName = store.activeProfile?.displayName ?? "BUDget"
        workspace = store.workspaceMode.rawValue
        monthTitle = month.formatted(.dateTime.month(.wide).year())
        generatedAt = Date()
        accentHex = store.activeAccent.primaryHex
        glowHex = store.activeAccent.highlightHex
        localeIdentifier = locale
        income = monthTx.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
        expenses = monthTx.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
        assets = store.totalAssets
        liabilities = store.totalLiabilities

        categories = store.categories.map { cat in
            CategoryLine(
                name: cat.name,
                spent: monthTx.filter { $0.categoryId == cat.id && $0.type == .expense }.reduce(0) { $0 + $1.amount },
                limit: cat.budgetLimit,
                colorHex: cat.colorHex
            )
        }
        .filter { $0.spent > 0 || $0.limit > 0 }
        .sorted { $0.spent > $1.spent }

        bills = store.monthlyBills.sorted { $0.dayOfMonth < $1.dayOfMonth }.map {
            Line(label: "\($0.name) • day \($0.dayOfMonth)", value: "\(money($0.netAmount)) \($0.isPaidThisMonth ? "✓ paid" : "due")", tint: $0.isPaidThisMonth ? .green : .orange)
        }
        subscriptions = store.detectedSubscriptions.prefix(10).map {
            Line(label: "\($0.displayName) (\($0.cadence.rawValue))", value: money($0.monthlyEquivalent) + "/mo" + ($0.isPriceHike ? " ↑" : ""), tint: $0.isPriceHike ? .red : .white)
        }
        let merchants = Dictionary(grouping: monthTx.filter { $0.type == .expense }, by: \.title)
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.1 > $1.1 }
            .prefix(6)
        topMerchants = merchants.map { Line(label: $0.0, value: money($0.1)) }
        owedToYou = store.totalOwedToYouFromSplits
        splitLines = store.billSplits.filter { !$0.isFullySettled }.prefix(8).map { split in
            let unpaid = split.shares.filter { !$0.isPaid }.map(\.memberName).joined(separator: ", ")
            return Line(label: "\(split.title) — \(unpaid)", value: money(split.outstandingAmount), tint: .green)
        }
        isBusiness = store.isBusinessWorkspace || !store.businessInvoices.isEmpty || !store.expenseClaims.isEmpty
        var biz: [Line] = []
        if isBusiness {
            biz.append(Line(label: "Paid invoices", value: money(store.businessPaidInvoicesTotal), tint: .green))
            biz.append(Line(label: "Outstanding receivables", value: money(store.businessOutstandingReceivables), tint: .orange))
            biz.append(Line(label: "VAT / tax reserve (\(String(format: "%.1f", store.businessTaxRatePercent))%)", value: money(store.businessTaxCollectedReserve)))
            let approvedClaims = store.expenseClaims.filter { $0.status == .approved }
            biz.append(Line(label: "Approved expense claims (\(approvedClaims.count))", value: money(approvedClaims.reduce(0) { $0 + $1.amount })))
            biz.append(Line(label: "Claim tax recoverable", value: money(approvedClaims.reduce(0) { $0 + $1.taxAmount })))
            biz.append(Line(label: "Pending claims", value: "\(store.pendingExpenseClaimsCount)"))
            for invoice in store.businessInvoices.sorted(by: { $0.issueDate > $1.issueDate }).prefix(6) {
                let total = invoice.subtotalAmount * (1 + invoice.taxRatePercent / 100)
                biz.append(Line(label: "\(invoice.invoiceNumber) • \(invoice.clientName)", value: "\(money(total)) \(invoice.status.rawValue)"))
            }
        }
        businessLines = biz
    }
}

struct MonthlyReportDocument: View {
    let snapshot: MonthlyReportSnapshot

    private var accent: Color { Color(hex: snapshot.accentHex) ?? .purple }
    private var glow: Color { Color(hex: snapshot.glowHex) ?? .purple }
    private func money(_ v: Double) -> String { v.formattedCurrency(localeIdentifier: snapshot.localeIdentifier) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("BUDget • H²")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(glow)
                        .kerning(1.5)
                    Text("\(snapshot.monthTitle) Financial Report")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                    Text("\(snapshot.accountName) • \(snapshot.workspace) workspace")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                Text("H²")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(LinearGradient(colors: [accent, glow], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            // KPIs
            HStack(spacing: 10) {
                kpi("Net worth", money(snapshot.assets - snapshot.liabilities), tint: (snapshot.assets - snapshot.liabilities) >= 0 ? .green : .red)
                kpi("Income", money(snapshot.income), tint: .green)
                kpi("Spent", money(snapshot.expenses), tint: .orange)
                kpi("Net", money(snapshot.income - snapshot.expenses), tint: snapshot.income >= snapshot.expenses ? .green : .red)
            }
            HStack(spacing: 10) {
                kpi("Assets", money(snapshot.assets), tint: .white)
                kpi("Liabilities", money(snapshot.liabilities), tint: .pink)
                kpi("Owed to you", money(snapshot.owedToYou), tint: .cyan)
            }

            if !snapshot.categories.isEmpty {
                section("CATEGORY BREAKDOWN") {
                    ForEach(snapshot.categories) { line in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Circle().fill(Color(hex: line.colorHex) ?? accent).frame(width: 7, height: 7)
                                Text(line.name).font(.system(size: 11, weight: .semibold))
                                Spacer()
                                Text("\(money(line.spent)) / \(money(line.limit))")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(line.limit > 0 && line.spent > line.limit ? .red : .white.opacity(0.85))
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.1))
                                    Capsule().fill(line.limit > 0 && line.spent > line.limit ? Color.red : (Color(hex: line.colorHex) ?? accent))
                                        .frame(width: geo.size.width * min(line.limit > 0 ? line.spent / line.limit : (line.spent > 0 ? 1 : 0), 1))
                                }
                            }
                            .frame(height: 5)
                        }
                    }
                }
            }

            twoColumn(left: ("BILLS", snapshot.bills), right: ("TOP MERCHANTS", snapshot.topMerchants))
            twoColumn(left: ("RECURRING CHARGES", snapshot.subscriptions), right: ("UNSETTLED SPLITS", snapshot.splitLines))

            if snapshot.isBusiness {
                section("BUSINESS — VAT, INVOICES & CLAIMS") {
                    ForEach(snapshot.businessLines) { lineRow($0) }
                }
            }

            Text("Generated by BUDget on \(snapshot.generatedAt.formatted(date: .long, time: .shortened)). Figures reflect entries logged in the app.")
                .font(.system(size: 8))
                .foregroundStyle(.white.opacity(0.45))
        }
        .foregroundStyle(.white)
        .padding(32)
        .background(
            LinearGradient(colors: [Color(red: 0.03, green: 0.01, blue: 0.07), Color(red: 0.08, green: 0.03, blue: 0.16)], startPoint: .top, endPoint: .bottom)
        )
        .environment(\.colorScheme, .dark)
    }

    private func kpi(_ title: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased()).font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.06))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.4)))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(glow).kerning(1.2)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func lineRow(_ line: MonthlyReportSnapshot.Line) -> some View {
        HStack(alignment: .top) {
            Text(line.label).font(.system(size: 10)).lineLimit(2)
            Spacer(minLength: 8)
            Text(line.value).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(line.tint)
        }
    }

    @ViewBuilder
    private func twoColumn(left: (String, [MonthlyReportSnapshot.Line]), right: (String, [MonthlyReportSnapshot.Line])) -> some View {
        if !left.1.isEmpty || !right.1.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                section(left.0) {
                    if left.1.isEmpty { Text("None").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)) }
                    ForEach(left.1) { lineRow($0) }
                }
                section(right.0) {
                    if right.1.isEmpty { Text("None").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)) }
                    ForEach(right.1) { lineRow($0) }
                }
            }
        }
    }
}

struct MonthlyReportView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var month = Date()
    @State private var pdfURL: URL?
    @State private var isRendering = false

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)
                ScrollView {
                    VStack(spacing: 14) {
                        DatePicker("Month", selection: $month, displayedComponents: .date)
                            .padding(12)
                            .h2ObsidianCard(cornerRadius: 14, accent: store.activeAccent)
                        HStack {
                            Button {
                                isRendering = true
                                pdfURL = MonthlyReportExporter.makePDF(store: store, month: month)
                                isRendering = false
                            } label: {
                                Label(pdfURL == nil ? "Create PDF" : "Recreate PDF", systemImage: "doc.richtext.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(store.activeAccent.primary)
                            if let pdfURL {
                                ShareLink(item: pdfURL) {
                                    Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .disabled(isRendering)

                        // Live preview of exactly what goes into the PDF.
                        MonthlyReportDocument(snapshot: .init(store: store, month: month))
                            .frame(width: 612)
                            .scaleEffect(0.55, anchor: .top)
                            .frame(height: 900, alignment: .top)
                            .clipped()
                    }
                    .padding()
                }
            }
            .navigationTitle("Monthly Report")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: month) { _, _ in pdfURL = nil }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Security & Password

struct SecurityCenterView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore

    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var message: (text: String, isError: Bool)?
    @State private var memberPins: [UUID: String] = [:]

    private var strength: (label: String, color: Color, score: Double) {
        var score = 0
        if newPassword.count >= 8 { score += 1 }
        if newPassword.count >= 12 { score += 1 }
        if newPassword.rangeOfCharacter(from: .decimalDigits) != nil { score += 1 }
        if newPassword.rangeOfCharacter(from: .uppercaseLetters) != nil && newPassword.rangeOfCharacter(from: .lowercaseLetters) != nil { score += 1 }
        if newPassword.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil { score += 1 }
        switch score {
        case 0...1: return ("Weak", .red, 0.2)
        case 2...3: return ("OK", .orange, 0.55)
        default: return ("Strong", .green, 1)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Current password", text: $current)
                        .textContentType(.password)
                    SecureField("New password (8+ characters)", text: $newPassword)
                        .textContentType(.newPassword)
                    SecureField("Confirm new password", text: $confirm)
                        .textContentType(.newPassword)
                    if !newPassword.isEmpty {
                        HStack {
                            ProgressView(value: strength.score).tint(strength.color)
                            Text(strength.label).font(.caption.weight(.bold)).foregroundStyle(strength.color)
                        }
                    }
                    Button("Change Password") {
                        switch store.changeActivePassword(current: current, new: newPassword, confirm: confirm) {
                        case .success:
                            message = ("Password updated for @\(store.activeProfile?.username ?? "account").", false)
                            current = ""; newPassword = ""; confirm = ""
                        case .failure(let error):
                            message = (error.localizedDescription, true)
                        }
                    }
                    .fontWeight(.bold)
                    .disabled(current.isEmpty || newPassword.isEmpty || confirm.isEmpty)
                    if let message {
                        Label(message.text, systemImage: message.isError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(message.isError ? .red : .green)
                    }
                } header: {
                    Text("Account password — @\(store.activeProfile?.username ?? "")")
                } footer: {
                    Text("Your password is stored only as a salted SHA-256 hash. The new password stays in effect across launches.")
                }
                .listRowBackground(H2Theme.obsidianSurface)

                if !store.familyMembers.isEmpty {
                    Section("Family member PINs") {
                        ForEach(store.familyMembers) { member in
                            pinRow(name: "\(member.avatarEmoji) \(member.name)", id: member.id) { pin in
                                var updated = member
                                updated.pinCode = pin
                                store.updateFamilyMember(updated)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                if !store.businessMembers.isEmpty {
                    Section("Team member PINs") {
                        ForEach(store.businessMembers) { member in
                            pinRow(name: "\(member.avatarEmoji) \(member.name)", id: member.id) { pin in
                                var updated = member
                                updated.pinCode = pin
                                store.updateBusinessMember(updated)
                            }
                        }
                    }
                    .listRowBackground(H2Theme.obsidianSurface)
                }

                Section("App lock") {
                    Toggle("Require \(NotificationAndSecurityService.biometryDisplayName()) to open", isOn: $store.isBiometricLockEnabled)
                    Toggle("Privacy Mode (hide amounts)", isOn: $store.isPrivacyMode)
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Security Center")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func pinRow(name: String, id: UUID, save: @escaping (String) -> Void) -> some View {
        HStack {
            Text(name)
            Spacer()
            SecureField("New 4-digit PIN", text: Binding(
                get: { memberPins[id] ?? "" },
                set: { memberPins[id] = String($0.filter(\.isNumber).prefix(4)) }
            ))
            .h2DecimalKeyboard()
            .frame(width: 130)
            .multilineTextAlignment(.trailing)
            Button("Set") {
                if let pin = memberPins[id], pin.count == 4 {
                    save(pin)
                    memberPins[id] = nil
                    message = ("PIN updated for \(name).", false)
                }
            }
            .disabled((memberPins[id] ?? "").count != 4)
        }
    }
}
