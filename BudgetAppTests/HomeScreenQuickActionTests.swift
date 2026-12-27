import Testing
@testable import BudgetApp

@MainActor
struct HomeScreenQuickActionTests {
    @Test func shortcutWaitsUntilTheAppIsReadyThenRunsOnce() {
        let center = QuickActionCenter()
        center.pending = .addIncome
        #expect(center.take(whenReady: false) == nil)
        #expect(center.pending == .addIncome)
        #expect(center.take(whenReady: true) == .addIncome)
        #expect(center.take(whenReady: true) == nil)
    }

    @Test func everyShortcutHasAnArabicTitle() {
        // iOS shows at most four.
        #expect(HomeScreenQuickAction.allCases.count <= 4)
        for action in HomeScreenQuickAction.allCases {
            #expect(H2L10n.t(action.title, language: .arabic) != action.title)
        }
    }
}
