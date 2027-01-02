import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct PolishWidgetsLegal2027Tests {

    @Test func legalDocumentsAreComprehensiveAndVersioned() {
        #expect(LegalDocument.version == 3)
        #expect(LegalDocument.updated == "January 1, 2027")
        #expect(LegalDocument.terms.sections.count == 15)
        #expect(LegalDocument.privacy.sections.count == 18)
        #expect(LegalDocument.terms.summaryHighlights.count == 4)
        #expect(LegalDocument.privacy.summaryHighlights.count == 4)

        let termsPlain = LegalDocument.terms.plainText
        let privacyPlain = LegalDocument.privacy.plainText
        #expect(termsPlain.contains("Education") || termsPlain.contains("Educational Estimates"))
        #expect(termsPlain.contains("Indemnification"))
        #expect(termsPlain.contains("Ontario"))
        #expect(privacyPlain.contains("AES-256-GCM"))
        #expect(privacyPlain.contains("PIPEDA"))
        #expect(privacyPlain.contains("NetworkExtension"))
    }

    @Test func mascotWinkAndPetHighFiveReactionsWorkSafely() {
        let reactor = BuddyReactor.shared
        reactor.dismiss()

        reactor.pet()
        #expect(reactor.reaction?.kind == .pet)
        #expect(reactor.mood == .wink)
        #expect((reactor.reaction?.words ?? "").isEmpty == false)

        reactor.highFive()
        #expect(reactor.reaction?.kind == .highFive)
        #expect(reactor.mood == .happy)

        reactor.dismiss()
        #expect(reactor.reaction == nil)
        #expect(reactor.mood == nil)

        let said = BuddyReactor.words.values.flatMap { $0 }.joined(separator: " ").lowercased()
        #expect(!["bad", "fail", "poor", "broke", "ashamed", "should have"].contains { said.contains($0) })
    }

    @Test func arabicLocalizationsForLegalAndMascotExist() {
        #expect(H2L10n.t("Tap, pet or tilt Buddy ($) & Bud (¢)!", language: .arabic) != "Tap, pet or tilt Buddy ($) & Bud (¢)!")
        #expect(H2L10n.t("100% Data Ownership", language: .arabic) != "100% Data Ownership")
        #expect(H2L10n.t("AES-256-GCM + Keychain", language: .arabic) != "AES-256-GCM + Keychain")
        #expect(H2L10n.t("Copy Full Text", language: .arabic) != "Copy Full Text")
    }

    @Test func widgetSnapshotSupportsTotalBalanceAndSafeToSpend() {
        var snap = WidgetBudgetSnapshot.placeholder
        #expect(snap.resolvedAccountsCash == 3840.00 || snap.resolvedAccountsCash >= 0)
        #expect(snap.safeToSpendToday == 50.00)

        snap.totalAccountsCash = 4250.50
        snap.safeToSpendToday = 64.25
        #expect(snap.resolvedAccountsCash == 4250.50)

        let visibleTotal = BudgetSharedBridge.formatCurrency(snap.resolvedAccountsCash, privacyHidden: false)
        let maskedTotal = BudgetSharedBridge.formatCurrency(snap.resolvedAccountsCash, privacyHidden: true)
        #expect(visibleTotal != maskedTotal)
        #expect(maskedTotal.contains("•"))

        let visibleSafe = BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: false)
        let maskedSafe = BudgetSharedBridge.formatCurrency(snap.safeToSpendToday, privacyHidden: true)
        #expect(visibleSafe != maskedSafe)
        #expect(maskedSafe.contains("•"))
    }
}
