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
            let progressClamped = min(max(context.state.progress, 0), 1)
            let usedPercent = Int((progressClamped * 100).rounded())

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(accentFill.opacity(0.32))
                            Image(systemName: "chart.pie.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(accentPurple)
                        }
                        .frame(width: 22, height: 22)

                        Text("BUDget")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .frame(height: 24)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 6, height: 6)
                        Text("\(usedPercent)% used")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(accentFill.opacity(0.22))
                    .clipShape(Capsule())
                    .frame(height: 24)
                }
                DynamicIslandExpandedRegion(.center) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SAFE TODAY")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(accentPurple)
                                .tracking(0.6)
                                .lineLimit(1)
                            Text(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday, privacyHidden: isPrivacy))
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.white)
                        }

                        Spacer(minLength: 8)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text("BUDGET LEFT")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .tracking(0.6)
                                .lineLimit(1)
                            Text(BudgetSharedBridge.formatCurrency(max(0, context.state.remainingBudget), privacyHidden: isPrivacy))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(statusColor)
                        }
                    }
                    .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ProgressView(value: progressClamped)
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

                            Text("Spent: \(BudgetSharedBridge.formatCurrency(context.state.totalSpent, privacyHidden: isPrivacy))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                    .padding(.top, 6)
                }
            } compactLeading: {
                ZStack {
                    Circle()
                        .fill(accentFill.opacity(0.32))
                    Image(systemName: "dollarsign")
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(accentPurple)
                }
                .frame(width: 20, height: 20)
            } compactTrailing: {
                Text(Self.compactIslandCurrency(context.state.safeToSpendToday, privacyHidden: isPrivacy))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(statusColor)
            } minimal: {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 2.5)
                    Circle()
                        .trim(from: 0, to: max(0.05, progressClamped))
                        .stroke(
                            context.state.progress >= 0.9 ? Color.red : accentPurple,
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "dollarsign")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(width: 22, height: 22)
            }
            .contentMargins([.leading, .trailing], 14, for: .expanded)
            .contentMargins(.bottom, 12, for: .expanded)
            .contentMargins([.leading, .trailing], 5, for: .compactLeading)
            .contentMargins([.leading, .trailing], 6, for: .compactTrailing)
            .contentMargins(.all, 2, for: .minimal)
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
        return "\(sign)\(prefix)\(String(format: "%.2f", absVal))"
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
