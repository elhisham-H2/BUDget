import WidgetKit
import SwiftUI
import AppIntents
#if os(iOS)
import ActivityKit

// MARK: - Live Activity (Dynamic Island & Lock Screen Banner)

struct BudgetCycleLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BudgetCycleAttributes.self) { context in
            // Lock Screen / StandBy Live Activity Banner
            VStack(spacing: 10) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "chart.pie.fill")
                            .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                        Text("H² \(context.attributes.monthTitle)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Text("Safe Today: \(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday))")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.green)
                }

                ProgressView(value: context.state.progress)
                    .tint(context.state.progress >= 0.9 ? .red : Color(red: 0.753, green: 0.518, blue: 0.988))

                HStack {
                    Text("Spent \(BudgetSharedBridge.formatCurrency(context.state.totalSpent)) of \(BudgetSharedBridge.formatCurrency(context.state.totalBudgetLimit))")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let bill = context.state.nextBillName, let days = context.state.nextBillDays {
                        Text("\(bill) in \(max(0, days))d")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.05, green: 0.02, blue: 0.11))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SAFE TODAY")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
                        Text(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday))
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("BUDGET USED")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text("\(Int(context.state.progress * 100))%")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(context.state.progress >= 0.9 ? .red : .green)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        ProgressView(value: context.state.progress)
                            .tint(context.state.progress >= 0.9 ? .red : Color(red: 0.753, green: 0.518, blue: 0.988))
                        HStack {
                            Text("Today: \(BudgetSharedBridge.formatCurrency(context.state.todaySpend))")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Text("Left: \(BudgetSharedBridge.formatCurrency(max(0, context.state.remainingBudget)))")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.green)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "dollarsign.circle.fill")
                    .foregroundStyle(Color(red: 0.753, green: 0.518, blue: 0.988))
            } compactTrailing: {
                Text(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday, compact: true))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.green)
            } minimal: {
                Gauge(value: context.state.progress) {
                    Image(systemName: "dollarsign")
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(context.state.progress >= 0.9 ? .red : Color(red: 0.753, green: 0.518, blue: 0.988))
            }
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            .keylineTint(Color(red: 0.753, green: 0.518, blue: 0.988))
        }
    }
}
#endif

// MARK: - Control Center & Action Button Controls

struct QuickCoffeeControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.QuickCoffeeControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: QuickLogExpenseWidgetIntent(
                title: "Coffee",
                amount: 5.0,
                categoryHint: "Food"
            )) {
                Label("Log CA$5 Coffee", systemImage: "cup.and.saucer.fill")
            } actionLabel: { isRunning in
                Text(isRunning ? "Logging…" : "CA$5 Coffee")
            }
        }
        .displayName("Quick CA$5 Coffee")
        .description("Instantly log a CA$5 coffee expense from Control Center or Action Button.")
    }
}

struct OpenAddTransactionControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenAddControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenAddTransactionControlIntent()) {
                Label("Add Transaction", systemImage: "plus.circle.fill")
            }
        }
        .displayName("Log Transaction")
        .description("Open BUDget straight to the Add Transaction screen.")
    }
}

struct PrivacyModeControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.PrivacyModeControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: Self.kind,
            provider: PrivacyControlValueProvider()
        ) { isHidden in
            ControlWidgetToggle(
                "H² Privacy Mode",
                isOn: isHidden,
                action: TogglePrivacyModeControlIntent()
            ) { isOn in
                Label(
                    isOn ? "Hidden" : "Visible",
                    systemImage: isOn ? "eye.slash.fill" : "eye.fill"
                )
            }
        }
        .displayName("H² Privacy Mode")
        .description("Hide or show dollar balances across your BUDget & Buddy H² widgets.")
    }
}

struct PrivacyControlValueProvider: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        BudgetSharedBridge.isPrivacyModeEnabled()
    }
}
