import SwiftUI
import WidgetKit

struct WatchMoneyWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchBuddySafeWidget()
        WatchCashAccountsWidget()
        WatchDebtGuardWidget()
        WatchTransactionsWidget()
        WatchBillsWidget()
        WatchSavingsGoalsWidget()
        WatchSpendingPulseWidget()
    }
}

struct WatchLifestyleWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchWeatherWidget()
        WatchClockWidget()
        WatchPrayerWidget()
        WatchPlannerWidget()
        WatchTasbihWidget()
    }
}

@main
struct BudgetWatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchMoneyWidgetsBundle().body
        WatchLifestyleWidgetsBundle().body
    }
}
