import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Authoritative Privacy Policy and Terms & Conditions bundled in-app.
/// `PRIVACY.md` and `TERMS.md` hold the identical text for the App Store & repository.
enum LegalDocument: String, Identifiable {
    case terms, privacy

    /// Bump this whenever material clauses change so users can be prompted to re-acknowledge.
    static let version = 3
    static let support = URL(string: "https://github.com/elhisham-H2/BUDget/issues")
    static let updated = "January 1, 2027"

    var id: String { rawValue }
    var title: String { self == .terms ? "Terms & Conditions" : "Privacy Policy" }
    var subtitle: String {
        self == .terms
            ? "Clear rules for personal finance, local vaults, subscriptions, AI estimates, and your ownership rights."
            : "Zero ads, zero trackers, local-first cryptography, and exact transparency over optional features."
    }

    var summaryHighlights: [(icon: String, title: String)] {
        switch self {
        case .terms:
            return [
                ("person.crop.circle.badge.checkmark", "100% Data Ownership"),
                ("exclamationmark.shield.fill", "Estimates, Not Advice"),
                ("creditcard.fill", "Apple Storefront Billing"),
                ("building.columns.fill", "Not a Bank or Broker")
            ]
        case .privacy:
            return [
                ("iphone.and.arrow.forward", "On-Device First"),
                ("lock.shield.fill", "AES-256-GCM + Keychain"),
                ("eye.slash.fill", "Zero Ads & Zero Trackers"),
                ("heart.text.square.fill", "Health Never Cloud-Synced")
            ]
        }
    }

    var sections: [(title: String, text: String)] {
        switch self {
        case .terms:
            return [
                (
                    "1. Acceptance & Eligibility",
                    "By creating a profile, unlocking a local vault, or using BUDget on iOS, iPadOS, macOS, watchOS, or tvOS, you agree to these Terms & Conditions and the BUDget Privacy Policy. You must be at least 13 years old to create an independent profile, or the minimum age required by law where you live. If you are under 18 (or the age of majority in your jurisdiction), you may use BUDget only with the consent and supervision of a parent or legal guardian, including inside a supervised Family workspace profile."
                ),
                (
                    "2. License & Permissible Use",
                    "BUDget grants you a limited, personal, non-exclusive, non-transferable, revocable license to use the app for personal, household, student, or sole-proprietor budgeting and record organization on Apple-branded devices you own or control, subject to Apple's Standard EULA. You may not reverse-engineer copy-protection mechanisms, redistribute the software commercially, scrape external APIs bundled for in-app lookups, use automation to abuse cloud storage quotas, or enter third-party personal or banking information without that person's explicit permission."
                ),
                (
                    "3. Educational Estimates — Not Professional Advice",
                    "All figures, charts, forecasts, cash-runway projections, safe-to-spend calculations, Work & Taxes estimators (income tax, CPP/EI, deductions, HST/GST reserves), investing & net-worth trackers, zakat / tithing calculators, wellness insights, cycle predictions, and AI-assisted coaching replies in BUDget are strictly educational and informational tools. They do NOT constitute licensed financial, investment, tax, accounting, legal, medical, or religious advice. Verify critical tax filings, payroll figures, benefit eligibility, medication schedules, and financial decisions with qualified professionals, the CRA, the IRS, your physician, or a trusted community scholar."
                ),
                (
                    "4. BUDget Is Not a Bank or Custodian",
                    "BUDget cannot initiate bank transfers, move money, issue credit, file tax returns, execute securities trades, or act as a money-services business. Financial institutions, loyalty programs, retail merchants, credit cards, and government entities displayed in the app are shown solely as organizational categories; BUDget has no affiliation with or endorsement from them. Your bank, card issuer, and broker statements remain the sole authoritative financial record."
                ),
                (
                    "5. On-Device AI & Wellness Disclaimers",
                    "Buddy ($) and Bud (¢) conversational coaching may use Apple Intelligence / FoundationModels running locally on supported hardware alongside deterministic heuristics. Generative AI outputs can occasionally contain math mistakes or misread context and should always be verified against your underlying numbers. Health, workout, sleep, cycle tracking, and symptom notes are for personal logging only—never use cycle predictions as contraception or to diagnose any medical condition. If you experience a physical or mental-health emergency, contact local emergency services (such as 911 or 9-8-8 in Canada and the United States) immediately."
                ),
                (
                    "6. Security Tools, Vaults & Recovery Responsibility",
                    "App Lock, PINs, the Card & ID Vault, the Password Vault, two-factor TOTP authenticator codes, Document Locker encrypted PDFs, and iCloud/local encrypted backup archives rely on cryptographic keys sealed on your device and passphrases you create. Because BUDget employs zero-knowledge client-side encryption for local vaults and password-protected backups, neither the developer nor Apple holds a backdoor key. If you lose your master passphrase, PIN, backup password, and recovery answers simultaneously, encrypted vault contents and backups cannot be recovered. The optional VPN & Encrypted DNS Shield interfaces with Apple's system NetworkExtension frameworks to route queries via user-selected resolvers (such as Cloudflare 1.1.1.1 or Quad9) or your own WireGuard configuration; network availability depends on your ISP and chosen endpoint."
                ),
                (
                    "7. Bank Feeds, Shortcuts & Email Alert Parsers",
                    "Apple Shortcuts automations (such as KOHO, Scotiabank, Interac e-Transfer, or card alerts), CSV/OFX/statement importers, OCR receipt scanning, and optional custom bank feed URLs process data solely under your direction. You are responsible for reviewing imported transactions for duplicates, currency conversion accuracy, or merchant misclassifications and for complying with the terms of any external feed provider URL you supply."
                ),
                (
                    "8. Free Tier, Auto-Renewing Plans, Trials & Regional Taxes",
                    "BUDget's core offline budgeting ledger remains free without time limits or advertisements. Optional Pro, Plus, Duo, Family, or Enterprise tiers unlock expanded automation, cloud sync capacity, advanced estimators, and companion utilities. Purchases are billed directly by Apple through your Apple Account on a weekly, monthly, or annual cycle (or lifetime option where offered) at the exact price displayed before confirmation, plus any applicable regional sales tax, GST, HST, PST, QST, or VAT calculated by Apple for your storefront. Subscriptions automatically renew unless canceled in your Apple Account Settings at least 24 hours before the current period or free trial ends. Apple manages all billing receipts, family sharing eligibility, and refund requests under App Store rules. Returning to the free tier never deletes your saved local ledger."
                ),
                (
                    "9. User Content & Cross-Device Continuity",
                    "You retain 100% ownership of every account, transaction, receipt, note, list, and setting you create in BUDget. Companion surfaces—including Home Screen & Lock Screen widgets, Live Activities, Control Center toggles, Apple Watch, and Apple TV—display local snapshots synchronized exclusively for your devices. Optional BUDget Cloud sync replicates permitted workspace records across devices signed into your account."
                ),
                (
                    "10. Exporting, Erasing & Termination",
                    "You may export your data at any time in JSON, CSV, or Accountant Tax ZIP formats from Settings, wipe local workspaces, delete your encrypted vault, or permanently delete your optional BUDget Cloud account directly inside Settings. We reserve the right to suspend cloud sync access for accounts that violate abuse protections, distribute malware via shared URLs, or attempt unauthorized access to cloud infrastructure."
                ),
                (
                    "11. Third-Party Services & Links",
                    "Certain optional features contact external services strictly on your behalf—for example MET Norway for weather forecasts, public FX and gold rate feeds, Have I Been Pwned k-anonymity password breach prefix checks, alquran.cloud / islamic.network / bible.helloao.org for scripture text and recitations, Apple Maps for travel ETAs and place search, or Google Firebase when BUDget Cloud is enabled. Each external service operates under its own terms and availability."
                ),
                (
                    "12. Warranty Disclaimer ('As Is')",
                    "To the maximum extent permitted by applicable law, BUDget and all related tools are provided \"AS IS\" and \"AS AVAILABLE\" without warranties of any kind, whether express, implied, or statutory, including implied warranties of merchantability, fitness for a particular purpose, uninterrupted uptime, notification delivery (such as bill, prayer, medication, or school reminders), or non-infringement. Always verify time-critical alerts independently."
                ),
                (
                    "13. Limitation of Liability",
                    "To the fullest extent permitted by mandatory law, in no event shall the developer or contributors of BUDget be liable for indirect, incidental, consequential, special, punitive, or exemplary damages—including lost savings, overdraft fees, missed tax deadlines, late payment penalties, investment losses, or data loss arising from device theft, forgotten vault credentials, or third-party outages. Where liability cannot legally be excluded, aggregate liability is capped at the greater of (a) the total subscription fees you paid for BUDget in the 12 months preceding the claim or (b) CAD $50. Nothing in these Terms limits non-waivable consumer rights under the laws of your jurisdiction."
                ),
                (
                    "14. Indemnification",
                    "You agree to indemnify and hold harmless the developer of BUDget from claims, losses, or legal costs arising out of your unlawful use of the app, violation of third-party rights, or misuse of custom feed URLs or shared records, except to the extent caused by our own willful misconduct or gross negligence."
                ),
                (
                    "15. Changes, Severability, Governing Law & Contact",
                    "We may update these Terms as features evolve and will increment the LegalDocument version and notify you in-app when material changes require renewed consent. If any clause is held unenforceable, the remaining clauses stay in full force. These Terms are governed by the laws of the Province of Ontario and the federal laws of Canada applicable therein (excluding conflict-of-laws rules), alongside mandatory consumer protection laws where you reside. Support questions may be opened via Get Help in Settings or at https://github.com/elhisham-H2/BUDget/issues (never include private financial or health details publicly)."
                )
            ]

        case .privacy:
            return [
                (
                    "1. Executive Summary & Zero-Tracking Commitment",
                    "BUDget is architected on a strict local-first, zero-surveillance principle: your budget ledger belongs on your device. We display zero third-party advertisements, embed zero behavioural advertising SDKs or analytics trackers, never build behavioral marketing profiles, and never sell, rent, or broker your personal, financial, faith, or health data to anyone."
                ),
                (
                    "2. Data Stored Locally on Your Device",
                    "Unless you explicitly sign in to optional BUDget Cloud, every account, transaction, category, bill, debt, paycheck, tax reserve, savings goal, shopping list, school deadline, timetable, prayer log, business client record, and reminder stays exclusively inside BUDget's private on-device application sandbox. Sensitive identity metadata—such as phone numbers, birthdays, and security recovery answers—are stored in Apple's hardware-backed iOS/macOS Keychain rather than plaintext files."
                ),
                (
                    "3. Vault Cryptography (AES-256-GCM & Keychain)",
                    "The Card & ID Vault, Password Vault, two-factor TOTP authenticator secrets, health cycle/wellness vault, and Document Locker encrypted PDFs are sealed on-device using 256-bit AES-GCM authenticated encryption backed by Cryptographic Keys stored solely inside your device Keychain with biometric/passcode protection. App Lock PINs and vault passwords are derived and verified using one-way salted cryptographic hashes and are never stored or transmitted in readable form."
                ),
                (
                    "4. Companion Devices, Widgets & Live Activities",
                    "If you use BUDget Home Screen widgets, Lock Screen complications, Control Center actions, Live Activities, Apple Watch, or Apple TV, BUDget writes a minimized display snapshot via your encrypted local App Group container, WatchConnectivity session, or private Apple Watch/TV handoff. Sensitive records—including Card & ID Vault payment numbers, PINs, TOTP secrets, health logs, and unmasked credentials—are excluded from Watch, TV, and Home Screen widget caches by design."
                ),
                (
                    "5. Bank Alerts, Shortcuts & Statement Imports",
                    "Automatic transaction capture via Apple Shortcuts (including KOHO, Scotiabank, Interac e-Transfer, Gmail/Mail purchase notifications, or Apple Pay card alerts) parses notification text 100% locally on your device. Importing CSV, OFX, QFX, PDF statements, or receipt photos runs entirely through local parsers and Apple's on-device Vision OCR framework—neither raw email credentials nor statement documents are ever sent to BUDget servers."
                ),
                (
                    "6. Optional BUDget Cloud Sync & Explicit Exclusions",
                    "Creating or signing into BUDget Cloud is completely optional. When enabled, your authentication identifier, display name, email, and core workspace budget ledger (including income, expenses, budgets, bills, debt plan, work/tax totals, receipt metadata without image binaries, car service summaries, and hangout locations rounded to ~1 km) are stored in Google Firebase Firestore restricted by security rules scoped strictly to your authenticated UID so your authorized devices can stay in sync. Even in BUDget Cloud, your Password Vault, TOTP codes, Card & ID Vault, App PINs, contact identity Keychain items, exact spending GPS coordinates, Apple Health metrics, cycle vault, faith logs, AI chat history, and raw receipt images are NEVER uploaded."
                ),
                (
                    "7. User-Controlled Encrypted Backups & Tax Archives",
                    "When you enable scheduled iCloud backups or manually export a BUDget backup file, the archive is encrypted locally using your chosen backup passphrase before being written to your chosen folder. Neither Apple nor the BUDget developer holds your passphrase or can decrypt those files. Generating an Accountant Tax ZIP creates a user-triggered archive on-device; temporary share copies are automatically wiped after sharing."
                ),
                (
                    "8. Apple Health, Wellness & Cycle Vault Isolation",
                    "Health & Wellness features remain disabled unless you opt in. Cycle dates, symptoms, medications, food notes, and custom workout logs live inside an encrypted local vault gated by Face ID / Touch ID / passcode and are strictly excluded from BUDget Cloud, backups shared across devices, and AI conversation memory. Metrics read from Apple HealthKit (steps, movement, exercise, stand, sleep, heart rate, respiratory readings) remain ephemeral in memory for display unless you explicitly enable the 'Show today on my widgets' toggle for daily activity rings on your own iPhone."
                ),
                (
                    "9. On-Device AI & Coach Memory",
                    "Buddy ($) and Bud (¢) coaching uses deterministic calculations plus Apple Intelligence (FoundationModels) executing locally on supported Apple Silicon hardware when enabled. Your coaching chats and explicit 'remember' notes stay on your device, are never uploaded for AI model training, and automatically reject storage of credit card numbers, passwords, or private health records."
                ),
                (
                    "10. VPN & Encrypted DNS Shield (NetworkExtension)",
                    "When you enable the optional VPN & Encrypted DNS Shield, BUDget configures Apple's system NetworkExtension APIs using either encrypted DNS-over-HTTPS / DNS-over-TLS resolvers (such as Cloudflare 1.1.1.1 or Quad9) or your own WireGuard server parameters. BUDget operates zero proxy servers of its own and maintains zero logs of your browsing history, DNS lookups, or IP traffic."
                ),
                (
                    "11. Location, Camera, Photos, Calendar & Notifications",
                    "System permissions are requested just-in-time only when you invoke an optional feature: Location computes local Qibla direction, prayer/Shabbat times, weather forecasts, nearby card perks, or optional spend tags; Camera & Photos scan receipts, barcodes, or class timetables; Calendar checks upcoming event times and drives Apple Maps ETA alerts so Buddy knows when to remind you to leave; Notifications deliver local bill, prayer/Athan, bedtime, school, expiry, and cycle alerts. None of these raw permissions grant server-side tracking, and any permission can be revoked anytime in OS Settings."
                ),
                (
                    "12. Third-Party Network Lookups (Minimum Necessary)",
                    "When you trigger specific online features, BUDget contacts external endpoints directly from your device without your name or account profile: (a) MET Norway (api.met.no) receives rounded ~1 km coordinates for weather; (b) public currency FX and bullion feeds fetch market exchange rates; (c) alquran.cloud, islamic.network, and bible.helloao.org deliver requested scripture chapters or audio streams (receiving only your IP and requested chapter); (d) Have I Been Pwned Password Check sends only the first 5 characters of a SHA-1 password hash (k-anonymity) so full passwords never leave your device; (e) Apple Maps resolves place search and travel ETAs; (f) custom bank feed URLs contact only the endpoint you explicitly enter."
                ),
                (
                    "13. Password Vault Breach Checks & App Store Purchases",
                    "Purchases and regional tax computation (HST, GST, PST, QST, US state sales tax, VAT) are processed solely by Apple through StoreKit and your Apple Account storefront. BUDget verifies active entitlement status only and never receives your Apple Account password or credit card number."
                ),
                (
                    "14. Data Retention & Permanent Deletion",
                    "Local data stays on your device until you delete entries, wipe a profile, or uninstall the app (user-exported backup files remain wherever you stored them). Deleting your optional BUDget Cloud account in Settings immediately purges your cloud Firestore document hierarchy. We retain zero shadow copies once cloud deletion completes."
                ),
                (
                    "15. Children & Family Workspaces",
                    "BUDget is not directed to children under 13 without verifiable parental consent. Within a supervised Family workspace, a parent or guardian creates and controls child allowance profiles solely on authorized family devices."
                ),
                (
                    "16. Your Regional Privacy Rights (PIPEDA, Quebec Law 25, GDPR, CCPA/CPRA)",
                    "Depending on where you live—including Canada (PIPEDA / Quebec Law 25), the EEA/UK (GDPR/UK GDPR), California (CCPA/CPRA), or other jurisdictions—you have the right to access, rectify, export in a portable format, restrict processing of, or permanently delete your personal data, and to withdraw consent at any time. Because BUDget stores most data locally under your control and never sells or shares personal data for cross-context behavioral advertising, you can exercise nearly all access, portability, and deletion rights directly inside Settings → Data & Cloud."
                ),
                (
                    "17. Security Incident Commitment",
                    "We minimize risk by keeping vaults client-side encrypted and limiting cloud payloads. Should a confirmed security vulnerability ever affect optional BUDget Cloud infrastructure, we will promptly patch the affected service, increment policy notices if required, and publish transparent remediation guidance through in-app notices and our official repository."
                ),
                (
                    "18. Policy Updates & Privacy Contact",
                    "When material privacy practices change, we update the LegalDocument version, revise this policy's date, and prompt in-app acknowledgment where required. For privacy requests, questions, or disclosures, use Get Help in Settings or submit a general inquiry (without personal or financial secrets) at https://github.com/elhisham-H2/BUDget/issues."
                )
            ]
        }
    }

    var plainText: String {
        let header = "BUDget \(title)\nUpdated \(Self.updated) (Version \(Self.version))\n\n\(subtitle)\n"
        let body = sections.map { "## \($0.title)\n\($0.text)" }.joined(separator: "\n\n")
        return "\(header)\n\(body)"
    }
}

struct LegalView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let document: LegalDocument

    @State private var searchText = ""
    @State private var copiedBanner = false

    private var filteredSections: [(index: Int, title: String, text: String)] {
        let indexed = document.sections.enumerated().map { (index: $0.offset, title: $0.element.title, text: $0.element.text) }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return indexed }
        return indexed.filter {
            store.l($0.title).localizedCaseInsensitiveContains(q)
            || store.l($0.text).localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                H2Theme.obsidianBackdrop(accent: store.activeAccent)

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 18) {
                            headerCard(proxy: proxy)

                            // In-document live search filter
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(.secondary)
                                TextField(store.l("Search clauses or topics…"), text: $searchText)
                                    .foregroundStyle(H2Theme.primaryText)
                                    .autocorrectionDisabled()
                                if !searchText.isEmpty {
                                    Button {
                                        withAnimation(reducesMotion ? nil : .easeOut(duration: 0.18)) { searchText = "" }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(H2Theme.obsidianSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(H2Theme.subtleStroke, lineWidth: 1))

                            if copiedBanner {
                                Label(store.l("Copied full text to clipboard"), systemImage: "checkmark.seal.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(.green)
                                    .transition(.scale.combined(with: .opacity))
                            }

                            if filteredSections.isEmpty {
                                VStack(spacing: 10) {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .font(.system(size: 30, weight: .bold))
                                        .foregroundStyle(store.activeAccent.inkHighlight)
                                    Text(store.l("No matching clauses found"))
                                        .font(.headline.bold())
                                        .foregroundStyle(H2Theme.primaryText)
                                    Text(store.l("Try searching for vault, cloud, tax, health, AI, or billing."))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(24)
                                .h2ObsidianCard(cornerRadius: 22, accent: store.activeAccent)
                            } else {
                                ForEach(filteredSections, id: \.index) { item in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(store.l(item.title))
                                            .font(.system(.headline, design: .rounded, weight: .heavy))
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                            .accessibilityAddTraits(.isHeader)
                                        Text(store.l(item.text))
                                            .font(.subheadline)
                                            .foregroundStyle(H2Theme.primaryText.opacity(0.92))
                                            .lineSpacing(3)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(16)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .h2ObsidianCard(cornerRadius: 20, accent: store.activeAccent)
                                    .id(item.index)
                                }
                            }

                            if let support = LegalDocument.support {
                                Link(destination: support) {
                                    HStack(spacing: 10) {
                                        Image(systemName: "questionmark.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(store.activeAccent.inkHighlight)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(store.l("Questions or Legal Requests"))
                                                .font(.subheadline.bold())
                                                .foregroundStyle(H2Theme.primaryText)
                                            Text("github.com/elhisham-H2/BUDget/issues")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption.bold())
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(14)
                                    .h2ObsidianCard(cornerRadius: 18, accent: store.activeAccent)
                                }
                                .buttonStyle(.h2Press)
                            }
                        }
                        .padding(20)
                        .h2ReadableWidth()
                    }
                }
            }
            .navigationTitle(store.l(document.title))
            .h2InlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .h2Leading) {
                    Menu {
                        Button {
                            copyToClipboard(document.plainText)
                            withAnimation(reducesMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) {
                                copiedBanner = true
                            }
                            H2Haptic.success()
                            Task {
                                try? await Task.sleep(for: .seconds(2.4))
                                withAnimation { copiedBanner = false }
                            }
                        } label: {
                            Label(store.l("Copy Full Text"), systemImage: "doc.on.doc.fill")
                        }
                        ShareLink(item: document.plainText, subject: Text("BUDget \(document.title)")) {
                            Label(store.l("Share / Export"), systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.body.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.l("Done")) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func headerCard(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    "\(store.l("Updated")) \(LegalDocument.updated) · v\(LegalDocument.version)",
                    systemImage: document == .privacy ? "hand.raised.fill" : "doc.plaintext.fill"
                )
                .font(.system(.caption, design: .rounded, weight: .black))
                .foregroundStyle(store.activeAccent.inkHighlight)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(store.activeAccent.primary.opacity(0.18), in: Capsule())

                Spacer()

                Text("\(document.sections.count) \(store.l("sections"))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            Text(store.l(document.subtitle))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(H2Theme.primaryText)

            // At-a-glance highlight badges
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], spacing: 8) {
                ForEach(document.summaryHighlights, id: \.title) { badge in
                    HStack(spacing: 6) {
                        Image(systemName: badge.icon)
                            .font(.caption.bold())
                            .foregroundStyle(store.activeAccent.inkHighlight)
                        Text(store.l(badge.title))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(H2Theme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(H2Theme.obsidianElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            // Quick jump section pills
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(document.sections.enumerated()), id: \.offset) { idx, sec in
                            Button {
                                H2Haptic.tap()
                                withAnimation(reducesMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85)) {
                                    proxy.scrollTo(idx, anchor: .top)
                                }
                            } label: {
                                Text(store.l(sec.title))
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(H2Theme.primaryText)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(H2Theme.obsidianElevated, in: Capsule())
                            }
                            .buttonStyle(.h2Press)
                        }
                    }
                }
            }
        }
        .padding(16)
        .h2ObsidianCard(cornerRadius: 24, accent: store.activeAccent)
    }

    private func copyToClipboard(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

/// The box to tick before an account can be made. Never ticked for the person.
struct AgreementSection: View {
    @EnvironmentObject private var store: AppDataStore
    @Binding var hasAgreed: Bool
    @State private var document: LegalDocument?

    var body: some View {
        Section {
            Toggle(store.l("I agree to the Terms & Privacy Policy"), isOn: $hasAgreed).tint(store.activeAccent.primary)
            Button(store.l("Read the Terms & Conditions")) { document = .terms }
            Button(store.l("Read the Privacy Policy")) { document = .privacy }
        } footer: {
            Text(store.l("The short version: your budget stays on your device, there's no tracking, and BUDget gives estimates, not professional advice."))
        }
        .sheet(item: $document) { LegalView(document: $0).h2Sheet(store) }
    }

    /// When & what was agreed to, on this device.
    static func record(for profileID: UUID, now: Date = Date(), defaults: UserDefaults = .standard) {
        defaults.set(["version": LegalDocument.version, "date": now.timeIntervalSince1970], forKey: "h2_agreed_terms_\(profileID.uuidString)")
    }
}
