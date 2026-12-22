import WidgetKit
import SwiftUI

@main
struct BudgetWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NetBalanceOverviewWidget()
        CategoryBudgetWidget()
        UpcomingBillsWidget()
        SavingsGoalsWidget()
        #if os(iOS)
        BudgetCycleLiveActivity()
        #endif
        QuickCoffeeControlWidget()
        OpenAddTransactionControlWidget()
        PrivacyModeControlWidget()
    }
}
