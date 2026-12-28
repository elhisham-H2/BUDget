import Foundation
import Testing
@testable import BudgetApp

@MainActor
struct ArabicTests {
    @Test func readsBothWordLists() {
        #expect(H2L10n.t("Payday Mode", language: .arabic) == "يوم الراتب") // LocalizationService.swift
        #expect(H2L10n.t("Security Center", language: .arabic) == "مركز الأمان") // Localizable.strings
        #expect(H2L10n.t("Payday Mode", language: .english) == "Payday Mode")
        #expect(H2L10n.t("Not a phrase in BUDget", language: .arabic) == "Not a phrase in BUDget")
    }

    @Test func everyToolHasAnArabicName() {
        for tool in PowerTool.allCases {
            for text in [tool.title, tool.subtitle] { #expect(H2L10n.t(text, language: .arabic) != text, "\(text)") }
        }
    }
}
