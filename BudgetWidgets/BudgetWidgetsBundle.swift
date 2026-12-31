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

struct CoreFinanceAndFaithWidgets: WidgetBundle {
    var body: some Widget {
        NetBalanceOverviewWidget()
        CategoryBudgetWidget()
        UpcomingBillsWidget()
        SavingsGoalsWidget()
        PrayerTimesWidget()
        ShabbatWidget()
        FaithHolidaysWidget()
    }
}

struct ProUpgradeWidgets: WidgetBundle {
    var body: some Widget {
        WalletCoverWidget()
        FriendsSplitsWidget()
        TasbeehQuickWidget()
        SecurityVPNWidget()
        InvestWealthWidget()
        DebtPayoffWidget()
        PasswordVaultWidget()
        LunarHijriWidget()
        SpendingPulseWidget()
    }
}

struct SuperAppWidgets: WidgetBundle {
    var body: some Widget {
        MoneyDebtTransactionsWidget()
        ClockProWidget()
        PlannerNotesWidget()
    }
}

struct ControlAndActivityWidgets: WidgetBundle {
    var body: some Widget {
        #if os(iOS)
        BudgetCycleLiveActivity()
        #endif
        QuickLogControlWidget()
        OpenAddTransactionControlWidget()
        PrivacyModeControlWidget()
    }
}

@main
struct BudgetWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CoreFinanceAndFaithWidgets().body
        EverydayWidgets().body
        ProUpgradeWidgets().body
        SuperAppWidgets().body
        ControlAndActivityWidgets().body
    }
}
