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
                        .font(.system(size: 13))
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
                                Text(line.name).font(.system(size: 13, weight: .semibold))
                                Spacer()
                                Text("\(money(line.spent)) / \(money(line.limit))")
                                    .font(.system(size: 13, design: .monospaced))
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
                .font(.system(size: 12))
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
            Text(title.uppercased()).font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.6))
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
            Text(title).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(glow).kerning(1.2)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func lineRow(_ line: MonthlyReportSnapshot.Line) -> some View {
        HStack(alignment: .top) {
            Text(line.label).font(.system(size: 12)).lineLimit(2)
            Spacer(minLength: 8)
            Text(line.value).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(line.tint)
        }
    }

    @ViewBuilder
    private func twoColumn(left: (String, [MonthlyReportSnapshot.Line]), right: (String, [MonthlyReportSnapshot.Line])) -> some View {
        if !left.1.isEmpty || !right.1.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                section(left.0) {
                    if left.1.isEmpty { Text("None").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)) }
                    ForEach(left.1) { lineRow($0) }
                }
                section(right.0) {
                    if right.1.isEmpty { Text("None").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)) }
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
            .toolbar { ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }; ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: month) { _, _ in pdfURL = nil }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }
}

// MARK: - Security & Password

struct SecurityCenterView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @AppStorage(H2SecurityPreferences.privacyShieldKey) private var hidesInAppSwitcher = true
    @AppStorage(H2SecurityPreferences.relockGraceKey) private var relockGraceSeconds = 0

    @State private var hasPIN = AppPIN.isSet
    @State private var showingPINSetup = false
    @State private var message: (text: String, isError: Bool)?
    @State private var memberPins: [UUID: String] = [:]
    @State private var showingTwoFactorSetup = false
    @State private var showingDisableTwoFactor = false
    @State private var showingRegenerateCodes = false
    @State private var showingEncryptedBackup = false
    @State private var showingPasswordVault = false
    @State private var showingVPNShield = false
    @State private var revealedCodes: RevealedRecoveryCodes?
    @State private var memberPinLengths: [UUID: Int] = [:]
    @StateObject private var gate = IdentityGate()

    private var checkup: [SecurityCheckItem] { store.securityCheckup(hidesInAppSwitcher: hidesInAppSwitcher) }

    private var score: Int {
        let total = checkup.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return 0 }
        return Int((Double(checkup.filter(\.isPassing).reduce(0) { $0 + $1.weight }) / Double(total) * 100).rounded())
    }

    var body: some View {
        NavigationStack {
            Form {
                checkupSection
                vaultAndShieldSection
                passwordSection
                twoFactorSection
                appLockSection
                backupSection
                pinSections
                activitySection
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .identityGate(gate)
            .sheet(isPresented: $showingPINSetup) {
                PINSetupSheet {
                    hasPIN = true
                    store.setBiometricLock(true)
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingPasswordVault) {
                PasswordVaultView().environmentObject(store)
            }
            .sheet(isPresented: $showingVPNShield) {
                VPNShieldView().environmentObject(store)
            }
            .navigationTitle("Security Center")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { AskBuddyButton() }; ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showingTwoFactorSetup) {
                TwoFactorSetupSheet { codes in revealedCodes = RevealedRecoveryCodes(codes: codes) }
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingDisableTwoFactor) {
                PasswordAndCodeSheet(title: "Turn Off Two-Factor", needsCode: true, actionTitle: "Turn Off") { password, code in
                    guard store.disableTwoFactor(password: password, code: code) else {
                        return "Password or code is incorrect."
                    }
                    message = ("Two-factor authentication is off.", false)
                    return nil
                }
            }
            .sheet(isPresented: $showingRegenerateCodes) {
                PasswordAndCodeSheet(title: "New Recovery Codes", needsCode: false, actionTitle: "Generate") { password, _ in
                    guard let codes = store.regenerateRecoveryCodes(password: password) else {
                        return "Password is incorrect."
                    }
                    // Present after this sheet closes.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        revealedCodes = RevealedRecoveryCodes(codes: codes)
                    }
                    return nil
                }
            }
            .sheet(item: $revealedCodes) { item in
                RecoveryCodesSheet(codes: item.codes)
            }
            .sheet(isPresented: $showingEncryptedBackup) {
                EncryptedBackupSheet().environmentObject(store)
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    // MARK: Sections

    private var checkupSection: some View {
        Section {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: Double(score) / 100)
                        .stroke(scoreColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(score)")
                        .font(.system(.title2, design: .rounded, weight: .black))
                }
                .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 4) {
                    Text(score >= 90 ? "Locked down" : score >= 60 ? "Good — a few to go" : "Needs attention")
                        .font(.headline)
                    Text("\(checkup.filter(\.isPassing).count) of \(checkup.count) protections on")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            ForEach(checkup) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.isPassing ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(item.isPassing ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(H2L10n.t(item.title)).font(.subheadline.weight(.semibold))
                        Text(H2L10n.t(item.detail)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Security checkup — @\(store.activeProfile?.username ?? "")")
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var vaultAndShieldSection: some View {
        Section {
            Button {
                showingPasswordVault = true
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("Password Vault")).fontWeight(.semibold)
                        Text(store.l("AES-256-GCM encrypted logins, live 2FA codes & health audit")).font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "key.viewfinder").foregroundStyle(.green)
                }
            }

            Button {
                showingVPNShield = true
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.l("VPN & Encrypted DNS Shield")).fontWeight(.semibold)
                        Text(VPNShieldManager.shared.dnsProfileActive || VPNShieldManager.shared.tunnelState == .connected ? store.l("Protection active") : store.l("Block phishing & encrypt banking traffic"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "network.badge.shield.half.filled").foregroundStyle(.cyan)
                }
            }
        } header: {
            Text(store.l("Vault & Network Protection"))
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var scoreColor: Color { score >= 90 ? .green : score >= 60 ? .orange : .red }

    private var passwordSection: some View {
        Section {
            NavigationLink {
                ChangePasswordView().environmentObject(store)
            } label: {
                Label(store.activeProfile?.passwordHash.isEmpty == false ? "Change Password" : "Set a Password", systemImage: "key.fill")
            }
            if let message {
                Label(message.text, systemImage: message.isError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                    .font(.caption)
                    .foregroundStyle(message.isError ? .red : .green)
            }
            Toggle("Allow \(NotificationAndSecurityService.biometryDisplayName()) password reset", isOn: Binding(
                get: { store.activeProfile?.allowsDeviceOwnerPasswordReset ?? true },
                set: { allowed in
                    gate.run("Change password reset", store: store) { store.setDeviceOwnerPasswordReset(allowed) }
                }
            ))
        } header: {
            Text("Password")
        } footer: {
            Text("Passwords are stored only as a salted PBKDF2-SHA512 hash (210,000 rounds) and are never saved as text. After 5 wrong attempts sign-in locks for 30 seconds, doubling up to 15 minutes. \(store.activeProfile?.passwordChangedAt.map { "Last changed \($0.formatted(date: .abbreviated, time: .omitted))." } ?? "")")
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var twoFactorSection: some View {
        Section {
            if store.activeProfile?.isTwoFactorEnabled == true {
                Label("Two-factor is on", systemImage: "checkmark.shield.fill")
                    .foregroundStyle(.green)
                Button("Turn Off Two-Factor", role: .destructive) { showingDisableTwoFactor = true }
            } else {
                Button {
                    showingTwoFactorSetup = true
                } label: {
                    Label("Set Up Authenticator App", systemImage: "lock.rotation")
                        .fontWeight(.bold)
                }
            }
            HStack {
                Text("Recovery codes")
                Spacer()
                Text("\(store.activeProfile?.recoveryCodeHashes.count ?? 0) left")
                    .foregroundStyle(.secondary)
            }
            Button("Generate New Recovery Codes") { showingRegenerateCodes = true }
        } header: {
            Text("Two-factor authentication (2FA)")
        } footer: {
            Text("After your password, BUDget asks for a 6-digit code from an authenticator app (iOS Passwords, Google Authenticator, Microsoft Authenticator, Authy or 1Password). Recovery codes work once each, and let you sign in or reset your password if you lose your phone.")
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var appLockSection: some View {
        Section {
            Toggle("Lock BUDget when I leave", isOn: Binding(
                get: { store.isBiometricLockEnabled },
                set: { isOn in
                    gate.run(isOn ? "Turn on the app lock" : "Turn off the app lock", store: store) { store.setBiometricLock(isOn) }
                }
            ))
            if store.isBiometricLockEnabled {
                let unlockLabel = hasPIN
                    ? (AppPIN.mode == .pin ? "\(AppPIN.pinLength)-digit PIN" : AppPIN.mode.rawValue)
                    : NotificationAndSecurityService.biometryDisplayName()
                LabeledContent("Unlock with", value: unlockLabel)
            }
            Button(hasPIN ? "Change App Lock (PIN / Pattern / Passphrase)" : "Set Custom PIN, Pattern or Passphrase") {
                gate.run("Set the BUDget app lock", store: store) { showingPINSetup = true }
            }
            if hasPIN {
                Button("Remove Custom Lock", role: .destructive) {
                    gate.run("Remove the BUDget app lock", store: store) {
                        AppPIN.remove()
                        hasPIN = false
                    }
                }
            }
            Picker("Lock again", selection: Binding(
                get: { relockGraceSeconds },
                set: { seconds in
                    gate.run("Change when BUDget locks", store: store) { relockGraceSeconds = seconds }
                }
            )) {
                ForEach(H2SecurityPreferences.relockGraceOptions, id: \.seconds) { option in
                    Text(H2L10n.t(option.label)).tag(option.seconds)
                }
            }
            .disabled(!store.isBiometricLockEnabled)
            Toggle("Hide in App Switcher", isOn: Binding(
                get: { hidesInAppSwitcher },
                set: { hides in
                    if hides {
                        hidesInAppSwitcher = true
                    } else {
                        gate.run("Show balances in the App Switcher", store: store) { hidesInAppSwitcher = false }
                    }
                }
            ))
            Toggle("Privacy Mode (hide amounts)", isOn: $store.isPrivacyMode)
        } header: {
            Text("App lock & privacy")
        } footer: {
            Text("Hide in App Switcher covers your balances, cards and IDs whenever you leave the app. Your card vault is encrypted separately and always needs \(NotificationAndSecurityService.biometryDisplayName()).")
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private var backupSection: some View {
        Section {
            Button {
                showingEncryptedBackup = true
            } label: {
                Label("Export Encrypted Backup", systemImage: "lock.doc.fill")
            }
        } header: {
            Text("Backups")
        } footer: {
            Text("Encrypted backups use AES-256-GCM with a key derived from a password you choose. Without that password the file can't be read, even by us.")
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    @ViewBuilder
    private var pinSections: some View {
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
    }

    private var activitySection: some View {
        Section {
            let events = store.securityLog()
            if events.isEmpty {
                Text("No security events yet.").foregroundStyle(.secondary)
            }
            ForEach(events.prefix(20)) { event in
                HStack(spacing: 10) {
                    Image(systemName: event.kind.icon)
                        .foregroundStyle(event.kind.isWarning ? .orange : store.activeAccent.inkHighlight)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.kind.title + (event.detail.map { " · \($0)" } ?? ""))
                            .font(.subheadline)
                        Text(event.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Recent security activity")
        } footer: {
            Text("Wrong passwords, 2FA changes and recovery-code use show here so you can spot anything you didn't do.")
        }
        .listRowBackground(H2Theme.obsidianSurface)
    }

    private func pinRow(name: String, id: UUID, save: @escaping (String) -> Void) -> some View {
        let len = memberPinLengths[id] ?? 4
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name)
                Spacer()
                Menu("\(len) digits") {
                    Button("4 digits") { memberPinLengths[id] = 4 }
                    Button("6 digits") { memberPinLengths[id] = 6 }
                    Button("8 digits") { memberPinLengths[id] = 8 }
                }
                .font(.caption.bold())
                .foregroundStyle(store.activeAccent.inkHighlight)
            }
            HStack {
                SecureField("New \(len)-digit PIN", text: Binding(
                    get: { memberPins[id] ?? "" },
                    set: { memberPins[id] = String($0.filter(\.isNumber).prefix(len)) }
                ))
                .h2DecimalKeyboard()
                Spacer()
                Button("Set") {
                    if let pin = memberPins[id], pin.count == len {
                        save(pin)
                        memberPins[id] = nil
                        message = ("PIN updated for \(name).", false)
                    }
                }
                .disabled((memberPins[id] ?? "").count != len)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Password strength

// MARK: - 2FA setup

struct RevealedRecoveryCodes: Identifiable {
    let id = UUID()
    let codes: [String]
}

struct TwoFactorSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var store: AppDataStore
    var onEnabled: ([String]) -> Void

    @State private var secret = ""
    @State private var setupURL: URL?
    @State private var code = ""
    @State private var error: String?
    @State private var copied = false
    @State private var savedToVault = false
    @State private var savingVaultError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(store.l("Save this 2-factor code in Apple Passwords so iPhone suggests the 6-digit code above your keyboard automatically."))
                        .font(.subheadline)
                    if let setupURL {
                        Button {
                            openURL(setupURL)
                        } label: {
                            Label(store.l("Open in Apple Passwords"), systemImage: "key.fill")
                                .font(.headline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(store.activeAccent.primary)

                        Button {
                            Task { await saveToBudgetVault() }
                        } label: {
                            Label(
                                store.l(savedToVault ? "Saved to BUDget Vault" : "Also Save 2FA to BUDget Vault"),
                                systemImage: savedToVault ? "checkmark.shield.fill" : "lock.shield.fill"
                            )
                            .font(.subheadline.bold())
                        }
                        .foregroundStyle(savedToVault ? .green : store.activeAccent.inkHighlight)

                        if let savingVaultError {
                            Text(savingVaultError).font(.caption).foregroundStyle(.red)
                        }
                    }
                    if let setupURL, let cg = VaultBarcodeService.image(for: setupURL.absoluteString, format: .qr) {
                        Image(decorative: cg, scale: 1)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 190)
                            .padding(12)
                            .background(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .frame(maxWidth: .infinity)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.l("Or copy setup key manually")).font(.caption).foregroundStyle(.secondary)
                        Text(TOTP.formattedSecret(secret))
                            .font(.system(.callout, design: .monospaced, weight: .semibold))
                            .textSelection(.enabled)
                    }
                    Button(store.l(copied ? "Copied" : "Copy Key")) {
                        H2Clipboard.copy(secret, expiresAfter: 120)
                        copied = true
                    }
                } header: {
                    Text(store.l("1. Save to Apple Passwords or Authenticator"))
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    TextField(store.l("6-digit code"), text: $code)
                        .h2DecimalKeyboard()
                        .textContentType(.oneTimeCode)
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                    if let error {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                    Button(store.l("Verify & Turn On")) {
                        if let codes = store.confirmTwoFactorEnrollment(secret: secret, code: code) {
                            dismiss()
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(450))
                                onEnabled(codes)
                            }
                        } else {
                            error = "That code didn't match. Check your phone's time is set automatically and try the newest code."
                        }
                    }
                    .fontWeight(.bold)
                    .disabled(code.filter(\.isNumber).count != 6)
                } header: {
                    Text(store.l("2. Enter or AutoFill the 6-digit code"))
                } footer: {
                    Text(store.l("When Apple Passwords saves this key, the 6-digit code appears automatically above your iPhone keyboard."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l("Two-Factor Setup"))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(store.l("Cancel")) { dismiss() } } }
            .onAppear {
                if secret.isEmpty, let enrollment = store.beginTwoFactorEnrollment() {
                    secret = enrollment.secret
                    setupURL = enrollment.url
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func saveToBudgetVault() async {
        savingVaultError = nil
        let vault = PasswordVaultStore.shared
        if !vault.isUnlocked {
            let unlocked = await vault.unlock(profileId: store.activeProfileId)
            guard unlocked else {
                savingVaultError = vault.lastError ?? "Authentication failed."
                return
            }
        }
        let username = store.activeProfile?.username ?? "budget-account"
        if var existing = vault.entries.first(where: { $0.title == "BUDget Account (2FA)" && !$0.isDeleted }) {
            existing.username = username
            existing.totpSecret = secret
            existing.itemKind = .totp
            vault.addOrUpdate(existing)
        } else {
            let entry = PasswordVaultEntry(
                title: "BUDget Account (2FA)",
                username: username,
                password: "",
                urlString: "budgetapp://account",
                totpSecret: secret,
                notes: "Two-factor authenticator backup for BUDget account.",
                category: .login,
                itemKind: .totp
            )
            vault.addOrUpdate(entry)
        }
        savedToVault = true
        H2Haptic.success()
    }
}

struct RecoveryCodesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let codes: [String]
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(codes, id: \.self) { code in
                            Text(code)
                                .font(.system(.body, design: .monospaced, weight: .bold))
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.vertical, 6)
                    Button(copied ? "Copied" : "Copy All") {
                        H2Clipboard.copy(codes.joined(separator: "\n"), expiresAfter: 120)
                        copied = true
                    }
                    ShareLink(item: "BUDget recovery codes (each works once):\n" + codes.joined(separator: "\n")) {
                        Label("Save to Notes / Files", systemImage: "square.and.arrow.up")
                    }
                } header: {
                    Text("Save these somewhere safe")
                } footer: {
                    Text("This is the only time they're shown. Each code works once to sign in without your authenticator or to reset a forgotten password. BUDget keeps only a hash of them.")
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: .royalPurple))
            .navigationTitle("Recovery Codes")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("I Saved Them") { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}

/// Small reusable "confirm with password (and code)" form.
struct PasswordAndCodeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let needsCode: Bool
    let actionTitle: String
    /// Returns an error message, or nil on success.
    let action: (String, String) -> String?

    @State private var password = ""
    @State private var code = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Account password", text: $password)
                        .textContentType(.password)
                    if needsCode {
                        TextField("2FA code or recovery code", text: $code)
                            .textContentType(.oneTimeCode)
                            .autocorrectionDisabled(true)
                    }
                    if let error {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                    Button(actionTitle) {
                        if let message = action(password, code) {
                            error = message
                        } else {
                            dismiss()
                        }
                    }
                    .fontWeight(.bold)
                    .disabled(password.isEmpty || (needsCode && code.isEmpty))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: .royalPurple))
            .navigationTitle(H2L10n.t(title))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

// MARK: - Sign-in second step

struct TwoFactorPromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    var onSuccess: () -> Void

    @State private var code = ""
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("123456", text: $code)
                        .textContentType(.oneTimeCode)
                        .autocorrectionDisabled(true)
                        .font(.system(.title2, design: .monospaced, weight: .bold))
                        .focused($focused)
                        .onSubmit(verify)
                    if let error {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                    Button("Verify", action: verify)
                        .fontWeight(.bold)
                        .disabled(code.trimmingCharacters(in: .whitespaces).count < 6)
                } header: {
                    Text(store.l("Enter the code from Apple Passwords or your authenticator"))
                } footer: {
                    Text(store.l("Tap the 6-digit suggestion above the keyboard to AutoFill, or enter a recovery code (like K7QH-2MXD)."))
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Two-Factor Check")
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        store.cancelTwoFactorSignIn()
                        dismiss()
                    }
                }
            }
            .onAppear { focused = true }
        }
        .preferredColorScheme(store.preferredColorScheme)
        .interactiveDismissDisabled()
    }

    private func verify() {
        let outcome = store.completeTwoFactorSignIn(code: code)
        if outcome == .success {
            dismiss()
            onSuccess()
        } else {
            code = ""
            error = store.pendingTwoFactorChallenge == nil
                ? (outcome.message ?? "This sign-in expired. Enter your password again.")
                : outcome.message
            if store.pendingTwoFactorChallenge == nil, case .invalidCredentials = outcome {
                error = "This sign-in expired. Close and enter your password again."
            }
        }
    }
}

// MARK: - Forgot password

struct ForgotPasswordTarget: Identifiable {
    let id = UUID()
    let username: String
}

struct ForgotPasswordSheet: View {
    enum Method: String, CaseIterable, Identifiable {
        case device = "Face ID"
        case emailCode = "Email Code"
        case authenticator = "2FA Code"
        case recoveryCode = "Recovery Code"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    let initialUsername: String

    @State private var username = ""
    @State private var method: Method = .device
    @State private var emailCode = ""
    @State private var emailCodePreview: String?
    @State private var recoveryCode = ""
    @State private var twoFactorCode = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var error: String?
    @State private var success: String?
    @State private var isWorking = false

    private var profile: UserAccountProfile? { store.matchingProfile(forUsernameOrEmail: username) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Username or email", text: $username)
                        .h2EmailKeyboard()
                        .autocorrectionDisabled(true)
                    Picker("Verify with", selection: $method) {
                        Text(NotificationAndSecurityService.biometryDisplayName()).tag(Method.device)
                        Text("Email").tag(Method.emailCode)
                        Text("2FA Code").tag(Method.authenticator)
                        Text("Recovery").tag(Method.recoveryCode)
                    }
                    .pickerStyle(.segmented)
                    if method == .emailCode {
                        if let profile, !profile.email.isEmpty {
                            Button(emailCodePreview == nil ? "Send 6-Digit Email Code to \(profile.email)" : "Resend Email Code") {
                                let code = EmailVerificationService.shared.issueCode(for: profile.id, email: profile.email)
                                emailCodePreview = code
                                if let cloud = CloudAccount(profileID: profile.id) {
                                    Task { try? await cloud.sendPasswordReset(email: profile.email, language: store.appLanguage) }
                                }
                            }
                            if let emailCodePreview {
                                Text("Verification code issued (offline delivery): \(emailCodePreview)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            TextField("6-digit email verification code", text: $emailCode)
                                .textContentType(.oneTimeCode)
                                .h2DecimalKeyboard()
                        } else {
                            Text("Enter your username or registered email above first.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if method == .recoveryCode {
                        TextField("Recovery code (e.g. K7QH-2MXD)", text: $recoveryCode)
                            .autocorrectionDisabled(true)
                            .font(.system(.body, design: .monospaced))
                    } else if method == .authenticator || profile?.isTwoFactorEnabled == true {
                        TextField("Code from authenticator app", text: $twoFactorCode)
                            .textContentType(.oneTimeCode)
                            .h2DecimalKeyboard()
                    }
                } header: {
                    Text("Prove it's you")
                } footer: {
                    switch method {
                    case .device:
                        Text("Uses this iPhone's \(NotificationAndSecurityService.biometryDisplayName()) or passcode. Accounts with two-factor also need an authenticator code.")
                    case .emailCode:
                        Text("Sends a 10-minute 6-digit challenge tied to the account's registered email address.")
                    case .authenticator:
                        Text("Enter the current 6-digit code from your authenticator app. Two-factor must already be on for this account.")
                    case .recoveryCode:
                        Text("Each recovery code works once. Create them in Security Center → Two-factor.")
                    }
                }
                .listRowBackground(H2Theme.obsidianSurface)

                Section {
                    SecureField("New password", text: $newPassword)
                        .textContentType(.newPassword)
                    SecureField("Confirm new password", text: $confirm)
                        .textContentType(.newPassword)
                    PasswordRulesView(password: newPassword, personal: profile.map(store.personalInfo(for:)) ?? PersonalInfo())
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.red)
                    }
                    if let success {
                        Label(H2L10n.t(success), systemImage: "checkmark.seal.fill").font(.caption).foregroundStyle(.green)
                    }
                    Button {
                        reset()
                    } label: {
                        if isWorking { ProgressView() } else { Text("Reset Password").fontWeight(.bold) }
                    }
                    .disabled(isWorking || username.isEmpty || newPassword.isEmpty || confirm.isEmpty
                              || (method == .emailCode && emailCode.filter(\.isNumber).count != 6)
                              || (method == .recoveryCode && recoveryCode.isEmpty)
                              || (method == .authenticator && twoFactorCode.isEmpty))
                } header: {
                    Text("New password")
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .h2InteractiveKeyboardDismiss()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Reset Password")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(success == nil ? "Cancel" : "Done") { dismiss() } } }
            .onAppear {
                if username.isEmpty { username = initialUsername }
                if !NotificationAndSecurityService.hasDevicePasscode {
                    method = profile?.isTwoFactorEnabled == true ? .authenticator : .emailCode
                }
            }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func reset() {
        error = nil
        success = nil
        guard let profile else {
            error = PasswordResetError.accountNotFound.errorDescription
            return
        }
        switch method {
        case .emailCode:
            handle(store.resetPasswordWithEmailCode(usernameOrEmail: username, code: emailCode, newPassword: newPassword, confirm: confirm), profile: profile)
        case .authenticator:
            handle(store.resetPasswordWithAuthenticator(usernameOrEmail: username, code: twoFactorCode, newPassword: newPassword, confirm: confirm), profile: profile)
        case .recoveryCode:
            handle(store.resetPasswordWithRecoveryCode(usernameOrEmail: username, recoveryCode: recoveryCode, newPassword: newPassword, confirm: confirm), profile: profile)
        case .device:
            guard profile.allowsDeviceOwnerPasswordReset else {
                error = PasswordResetError.deviceResetNotAllowed.errorDescription
                return
            }
            isWorking = true
            Task {
                let auth = await NotificationAndSecurityService.authenticateDetailed(reason: "Reset the password for @\(profile.username)")
                isWorking = false
                guard auth.succeeded else {
                    error = auth.failureMessage ?? "Verification failed."
                    return
                }
                handle(store.resetPasswordAfterDeviceOwnerAuthentication(accountId: profile.id, twoFactorCode: twoFactorCode, newPassword: newPassword, confirm: confirm), profile: profile)
            }
        }
    }

    private func handle(_ result: Result<Void, PasswordResetError>, profile: UserAccountProfile) {
        switch result {
        case .success:
            success = "Password reset for @\(profile.username). Sign in with your new password."
            newPassword = ""; confirm = ""; recoveryCode = ""; twoFactorCode = ""; emailCode = ""
        case .failure(let failure):
            error = failure.errorDescription
        }
    }
}

// MARK: - Encrypted backup export

struct EncryptedBackupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppDataStore
    @State private var password = ""
    @State private var confirm = ""
    @State private var fileURL: URL?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Backup password (8+ characters)", text: $password)
                        .textContentType(.newPassword)
                    SecureField("Confirm backup password", text: $confirm)
                        .textContentType(.newPassword)
                    if let error {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                    Button("Encrypt Backup") { encrypt() }
                        .fontWeight(.bold)
                        .disabled(password.count < 8 || password != confirm)
                    if let fileURL {
                        ShareLink(item: fileURL) {
                            Label("Save or Share Encrypted Backup", systemImage: "square.and.arrow.up.fill")
                        }
                    }
                } footer: {
                    Text("Restore it from Settings → Import Backup or the sign-in screen; you'll need this password. If you forget it, the backup can't be opened.")
                }
                .listRowBackground(H2Theme.obsidianSurface)
            }
            .h2HideScrollBackground()
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle("Encrypted Backup")
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { cleanup(); dismiss() } } }
        }
        .preferredColorScheme(store.preferredColorScheme)
    }

    private func encrypt() {
        error = nil
        do {
            let data = try store.exportEncryptedBackup(password: password)
            let stamp = Date().formatted(.iso8601.year().month().day())
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("BUDget-Encrypted-Backup-\(stamp).json")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            fileURL = url
            password = ""; confirm = ""
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func cleanup() {
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }
}
