import SwiftUI

/// Kept in plain words. PRIVACY.md & TERMS.md hold the same text for the App Store page.
enum LegalDocument: String, Identifiable {
    case terms, privacy

    /// Raise this when either one changes in a way people should agree to again.
    static let version = 1
    static let support = URL(string: "https://github.com/elhisham-H2/BUDget/issues")
    static let updated = "December 27, 2026"

    var id: String { rawValue }
    var title: String { self == .terms ? "Terms & Conditions" : "Privacy Policy" }

    var sections: [(title: String, text: String)] {
        switch self {
        case .terms: [
            ("Using BUDget", "BUDget helps you plan and track your own money. You need to be at least 13, and under 18 you need a parent's or guardian's OK. Use it lawfully, and only add other people's details if they're fine with it."),
            ("Not professional advice", "BUDget, Buddy H², Work & Taxes, investing and zakat tools give general information and estimates. They aren't financial, tax, legal or religious advice. AI answers can be wrong. Check important numbers with your bank, the CRA or a professional before you act."),
            ("BUDget isn't a bank", "BUDget can't move your money, and it isn't connected to or endorsed by any bank, card, store or government shown in the app. Your bank's records are the official ones."),
            ("Your account", "Keep your passwords, PIN and recovery codes safe. Your budget is saved on your device, so nobody can get it back for you if you lose the device without a backup or BUDget Cloud."),
            ("Free version, plans & trials", "The free version stays free. Paid plans are billed by Apple to your Apple Account, weekly, monthly or yearly, at the price shown before you buy. A plan renews by itself unless you cancel at least 24 hours before the period ends. A free trial turns into a paid plan unless you cancel at least 24 hours before it ends. You can cancel any time in your Apple Account settings, and Apple handles refunds. If you go back to the free version, what you saved stays yours."),
            ("Your content", "What you enter belongs to you. You can export it, erase it or delete your account at any time."),
            ("When things go wrong", "BUDget is provided as it is. We work to keep it right, but we can't promise it will never have mistakes or stop working. As far as the law allows, we aren't responsible for money lost because of a wrong number, a missed reminder or lost data. Nothing here takes away rights you have under consumer law."),
            ("Changes & the law", "If these terms change in an important way, BUDget will ask you to agree again. The laws of Ontario and Canada apply, along with the consumer protection laws where you live.")
        ]
        case .privacy: [
            ("The short version", "Your budget stays on your device. There are no ads, no tracking and no analytics, and your information is never sold."),
            ("What stays on your device", "Accounts, transactions, cards, pay, tax receipts and everything else you enter. Your phone number and birthday are kept only in the device's Keychain. The Card & ID Vault is encrypted with a key that never leaves the device. Passwords and PINs are stored only as one-way codes, so nobody can read them. Your Apple Watch, Apple TV and widgets get a copy of the budget they show."),
            ("BUDget Cloud is your choice", "If you sign in to BUDget Cloud, your email, name and that budget are stored with Google Firebase so your other devices can show them. Rules allow only your account to open it. It isn't end-to-end encrypted, so the developer and Google could technically reach it to run or fix the service, or if the law requires it. Work, tax, receipt, car and hangout records are part of it, without receipt photos, and a hangout's place is rounded to about 1 km. The vault, passwords, PINs, private details, faith, health, investments and the places where you spent are never sent."),
            ("Your own backup", "If you turn on iCloud Backup, BUDget saves a copy in the folder you pick. It is encrypted on your device with your backup password first, so Apple and the developer can't read it. If you forget the password, nobody can open it."),
            ("Location, photos & notifications", "Used only if you allow them: to tag where you spent, suggest a card nearby and scan receipts. All of it is handled on your device. You can turn them off in Settings."),
            ("When BUDget uses the internet", "It downloads exchange rates, which doesn't include any of your information. Maps and place search use Apple Maps. If you add a bank feed link, BUDget contacts that address. Buddy H² uses Apple Intelligence on the device."),
            ("Purchases", "Apple handles payments. BUDget sees which plan you have, never your card or bank details."),
            ("Your choices", "Export or erase your data, delete an account, or delete BUDget Cloud and everything in it, all from Settings. Deleting the app removes what's on the device, though your own backups stay where you saved them."),
            ("Children", "BUDget isn't meant for children under 13 on their own. A parent can make a child's profile inside a family account on the parent's device."),
            ("Questions", "Use Get Help in Settings. If this policy changes in an important way, BUDget will tell you in the app.")
        ]
        }
    }
}

struct LegalView: View {
    @EnvironmentObject private var store: AppDataStore
    @Environment(\.dismiss) private var dismiss
    let document: LegalDocument

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("\(store.l("Updated")) \(LegalDocument.updated)").font(.caption).foregroundStyle(.secondary)
                    ForEach(document.sections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.l(section.title)).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(store.l(section.text)).font(.subheadline)
                        }
                    }
                }
                .foregroundStyle(H2Theme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(H2Theme.obsidianBackdrop(accent: store.activeAccent))
            .navigationTitle(store.l(document.title))
            .h2InlineNavigationTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(store.l("Done")) { dismiss() } } }
        }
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
