import SwiftUI
import WidgetKit

@main
struct BudgetWatchWidgetsBundle: WidgetBundle {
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
