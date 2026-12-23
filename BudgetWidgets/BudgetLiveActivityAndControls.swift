import WidgetKit
import SwiftUI
import AppIntents
#if os(iOS)
import ActivityKit

// MARK: - Live Activity (Dynamic Island & Lock Screen Banner)

struct BudgetCycleLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BudgetCycleAttributes.self) { context in
            let isPrivacy = BudgetSharedBridge.isPrivacyModeEnabled()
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
                    Text("Safe Today: \(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday, privacyHidden: isPrivacy))")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.green)
                }

                ProgressView(value: context.state.progress)
                    .tint(context.state.progress >= 0.9 ? .red : Color(red: 0.753, green: 0.518, blue: 0.988))

                HStack {
                    Text("Spent \(BudgetSharedBridge.formatCurrency(context.state.totalSpent, privacyHidden: isPrivacy)) of \(BudgetSharedBridge.formatCurrency(context.state.totalBudgetLimit, privacyHidden: isPrivacy))")
                        .font(.system(size: 11))
                        .monospacedDigit()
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
            let isPrivacy = BudgetSharedBridge.isPrivacyModeEnabled()
            let accentPurple = Color(red: 0.753, green: 0.518, blue: 0.988)
            let accentFill = Color(red: 0.486, green: 0.227, blue: 0.929)
            let statusColor: Color = context.state.progress >= 0.9 ? .red : .green

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SAFE TODAY")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(accentPurple)
                            .lineLimit(1)
                        Text(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday, privacyHidden: isPrivacy))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("BUDGET USED")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text("\(Int(context.state.progress * 100))%")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(statusColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ProgressView(value: context.state.progress)
                            .tint(context.state.progress >= 0.9 ? .red : accentPurple)
                        HStack(spacing: 8) {
                            Text("Today: \(BudgetSharedBridge.formatCurrency(context.state.todaySpend, privacyHidden: isPrivacy))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.white.opacity(0.82))
                            Spacer(minLength: 6)
                            if let bill = context.state.nextBillName, let days = context.state.nextBillDays {
                                Text("\(bill) • \(max(0, days))d")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .foregroundStyle(.orange)
                                Spacer(minLength: 6)
                            }
                            Text("Left: \(BudgetSharedBridge.formatCurrency(max(0, context.state.remainingBudget), privacyHidden: isPrivacy))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                    .padding(.bottom, 2)
                }
            } compactLeading: {
                ZStack {
                    ContainerRelativeShape()
                        .fill(accentFill.opacity(0.28))
                    Image(systemName: "dollarsign")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(accentPurple)
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(width: 22, height: 22)
            } compactTrailing: {
                Text(Self.compactIslandCurrency(context.state.safeToSpendToday, privacyHidden: isPrivacy))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 2)
            } minimal: {
                Gauge(value: context.state.progress) {
                    Image(systemName: "dollarsign")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(context.state.progress >= 0.9 ? .red : accentPurple)
                .padding(2)
            }
            .contentMargins([.leading, .trailing], 16, for: .expanded)
            .contentMargins([.top, .bottom], 12, for: .expanded)
            .contentMargins([.leading, .top, .bottom], 4, for: .compactLeading)
            .contentMargins([.trailing, .top, .bottom], 6, for: .compactTrailing)
            .contentMargins(.all, 4, for: .minimal)
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            .keylineTint(accentPurple)
        }
    }

    private static func compactIslandCurrency(_ value: Double, privacyHidden: Bool) -> String {
        if privacyHidden {
            return "••••"
        }
        let code = BudgetSharedBridge.activeCurrencyCode()
        let prefix: String
        switch code {
        case "CAD": prefix = "CA$"
        case "USD": prefix = "$"
        case "EUR": prefix = "€"
        case "GBP": prefix = "£"
        case "OMR": prefix = "﷼"
        default:
            let formatter = NumberFormatter()
            formatter.numberStyle = .currency
            formatter.locale = Locale(identifier: BudgetSharedBridge.activeLocaleIdentifier())
            formatter.currencyCode = code
            prefix = formatter.currencySymbol ?? "\(code) "
        }

        let absVal = abs(value)
        let sign = value < 0 ? "-" : ""
        if absVal >= 1_000_000 {
            return "\(sign)\(prefix)\(String(format: "%.1fM", absVal / 1_000_000))"
        }
        if absVal >= 1000 {
            return "\(sign)\(prefix)\(String(format: "%.1fk", absVal / 1000))"
        }
        if absVal >= 10 || absVal == absVal.rounded() {
            return "\(sign)\(prefix)\(Int(absVal.rounded()))"
        }
        return "\(sign)\(prefix)\(String(format: "%.1f", absVal))"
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
