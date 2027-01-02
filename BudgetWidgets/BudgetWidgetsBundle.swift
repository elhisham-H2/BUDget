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
        TotalBalanceWidget()
        SafeToSpendWidget()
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
        WalletAndPassesShowcaseWidget()
    }
}

struct SuperAppWidgets: WidgetBundle {
    var body: some Widget {
        MoneyDebtTransactionsWidget()
        ClockProWidget()
        PlannerNotesWidget()
        StreakAndChallengeWidget()
        CardPerksOptimizerWidget()
        SubscriptionsRadarWidget()
        CarAndFuelWidget()
        TaxAndWorkEstimatorWidget()
        CalculatorAndFXWidget()
        SuperHubCommandWidget()
    }
}

struct ControlAndActivityWidgets: WidgetBundle {
    var body: some Widget {
        #if os(iOS)
        BudgetCycleLiveActivity()
        ClockTimerLiveActivity()
        #endif
        QuickLogControlWidget()
        OpenAddTransactionControlWidget()
        PrivacyModeControlWidget()
    }
}

struct SuperControlWidgets: WidgetBundle {
    var body: some Widget {
        OpenClockControlWidget()
        OpenCalculatorControlWidget()
        OpenNotesControlWidget()
        OpenPasswordVaultControlWidget()
        ToggleVPNShieldControlWidget()
        OpenCheckoutControlWidget()
        OpenSearchControlWidget()
        OpenWrappedControlWidget()
    }
}

struct ClockWidgetsBundle: WidgetBundle {
    var body: some Widget {
        ObsidianAnalogClockWidget()
        DualWorldClockWidget()
        TypographyDigitalClockWidget()
        FocusStandByClockWidget()
    }
}

@main
struct BudgetWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CoreFinanceAndFaithWidgets().body
        EverydayWidgets().body
        ProUpgradeWidgets().body
        SuperAppWidgets().body
        ClockWidgetsBundle().body
        ControlAndActivityWidgets().body
        SuperControlWidgets().body
    }
}
