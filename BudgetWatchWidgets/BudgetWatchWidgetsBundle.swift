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
        WatchSubscriptionsComplication()
        WatchCardPerksComplication()
        WatchFXQuickComplication()
    }
}

struct WatchLifestyleWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchWeatherWidget()
        WatchClockWidget()
        WatchPrayerWidget()
        WatchPlannerWidget()
        WatchTasbihWidget()
        WatchStreakComplication()
        WatchHealthStepsComplication()
        WatchPassesPointsComplication()
    }
}

@main
struct BudgetWatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchMoneyWidgetsBundle().body
        WatchLifestyleWidgetsBundle().body
    }
}
