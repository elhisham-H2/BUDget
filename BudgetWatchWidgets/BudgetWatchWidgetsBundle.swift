import SwiftUI
import WidgetKit

private struct WatchCoreFinanceBundle: WidgetBundle {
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
    }
}

private struct WatchWellnessLifestyleBundle: WidgetBundle {
    var body: some Widget {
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

private struct WatchSectionsRingsBundle: WidgetBundle {
    var body: some Widget {
        WatchLifeRingsComplication()
        WatchCategoryBudgetsComplication()
        WatchSleepWaterComplication()
        WatchWorkMileageComplication()
        WatchCarCareComplication()
        WatchSecurityShieldComplication()
        WatchStudyNotesListsComplication()
        WatchSmartStackRegisterWidget()
    }
}

@main
struct BudgetWatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchCoreFinanceBundle().body
        WatchWellnessLifestyleBundle().body
        WatchSectionsRingsBundle().body
    }
}
