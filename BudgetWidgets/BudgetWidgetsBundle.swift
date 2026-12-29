import WidgetKit
import SwiftUI

@main
struct BudgetWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NetBalanceOverviewWidget()
        CategoryBudgetWidget()
        UpcomingBillsWidget()
        SavingsGoalsWidget()
        PrayerTimesWidget()
        ShabbatWidget()
        FaithHolidaysWidget()
        #if os(iOS)
        BudgetCycleLiveActivity()
        #endif
        QuickLogControlWidget()
        OpenAddTransactionControlWidget()
        PrivacyModeControlWidget()
    }
}
