import WidgetKit
import SwiftUI

/// A bundle holds ten at most, so these come as a group.
struct EverydayWidgets: WidgetBundle {
    var body: some Widget {
        WeatherWidget()
        DailyPrayerWidget()
        ListsWidget()
        ClassesWidget()
        BodyWidget()
        BuddyPlantWidget()
    }
}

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
        EverydayWidgets().body
        #if os(iOS)
        BudgetCycleLiveActivity()
        #endif
        QuickLogControlWidget()
        OpenAddTransactionControlWidget()
        PrivacyModeControlWidget()
    }
}
