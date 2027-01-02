import WidgetKit
import SwiftUI
import AppIntents
#if os(iOS)
import ActivityKit

// MARK: - Live Activity (Dynamic Island & Lock Screen Banner)

struct BudgetCycleLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BudgetCycleAttributes.self) { context in
            let isPrivacy = context.state.isPrivacyMode ?? BudgetSharedBridge.isPrivacyModeEnabled()
            let bannerGlow = context.state.accentGlowHex.flatMap { Color(hexString: $0) }
                ?? Color(red: 0.753, green: 0.518, blue: 0.988)
            // The Lock Screen has its own layout, chosen separately from the Dynamic Island.
            Group {
                if LiveActivityLook.lockStyle() == .compact {
                    Self.compactLockBanner(context.state, isPrivacy: isPrivacy, accent: bannerGlow)
                } else {
                    Self.fullLockBanner(context.state, month: context.attributes.monthTitle, isPrivacy: isPrivacy, accent: bannerGlow)
                }
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.05, green: 0.02, blue: 0.11))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
        } dynamicIsland: { context in
            let isPrivacy = context.state.isPrivacyMode ?? BudgetSharedBridge.isPrivacyModeEnabled()
            // Follow the active account's theme accent; fall back to Royal Purple for older states.
            let accentPurple = context.state.accentGlowHex.flatMap { Color(hexString: $0) }
                ?? Color(red: 0.753, green: 0.518, blue: 0.988)
            let accentFill = context.state.accentHex.flatMap { Color(hexString: $0) }
                ?? Color(red: 0.486, green: 0.227, blue: 0.929)
            let statusColor: Color = context.state.progress >= 0.9 ? .red : .green
            let progressClamped = min(max(context.state.progress, 0), 1)
            let usedPercent = Int((progressClamped * 100).rounded())
            let detail = Self.islandDetail(context.state, isPrivacy: isPrivacy)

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
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(height: 26)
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
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(accentFill.opacity(0.22))
                    .clipShape(Capsule())
                    .frame(height: 26)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("SAFE TODAY")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(accentPurple)
                                    .tracking(0.6)
                                    .lineLimit(1)
                                Text(BudgetSharedBridge.formatCurrency(context.state.safeToSpendToday, privacyHidden: isPrivacy))
                                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .foregroundStyle(.white)
                            }

                            Spacer(minLength: 8)

                            // iOS caps the expanded island at 160 pt, so this column replaces a row of its own.
                            VStack(spacing: 2) {
                                Text(detail.title)
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .tracking(0.6)
                                    .lineLimit(1)
                                Text(detail.value)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .foregroundStyle(detail.color)
                            }
                            .frame(maxWidth: 120)

                            Spacer(minLength: 8)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("BUDGET LEFT")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .tracking(0.6)
                                    .lineLimit(1)
                                Text(BudgetSharedBridge.formatCurrency(max(0, context.state.remainingBudget), privacyHidden: isPrivacy))
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .foregroundStyle(statusColor)
                            }
                        }

                        ProgressView(value: progressClamped)
                            .tint(context.state.progress >= 0.9 ? .red : accentPurple)

                        Self.quickActionRow(isPrivacy: isPrivacy, accent: accentPurple)
                    }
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
                // Sized by the island, which is narrower on some iPhones, so the ring is never cut off.
                ZStack {
                    Circle()
                        .inset(by: 1.25)
                        .stroke(Color.white.opacity(0.18), lineWidth: 2.5)
                    Circle()
                        .inset(by: 1.25)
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
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 22, maxHeight: 22)
            }
            .contentMargins([.leading, .trailing], 20, for: .expanded)
            .contentMargins(.bottom, 14, for: .expanded)
            .contentMargins([.leading, .trailing], 5, for: .compactLeading)
            .contentMargins([.leading, .trailing], 6, for: .compactTrailing)
            .widgetURL(URL(string: "budgetapp://tab/dashboard"))
            .keylineTint(accentPurple)
        }
    }

    // MARK: Lock Screen

    private static func fullLockBanner(
        _ state: BudgetCycleAttributes.ContentState,
        month: String,
        isPrivacy: Bool,
        accent: Color
    ) -> some View {
        VStack(spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("SAFE TODAY")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                    Text(money(state.safeToSpendToday, isPrivacy))
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(month.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text("\(money(max(0, state.remainingBudget), isPrivacy)) left")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(state.progress >= 0.9 ? .red : .green)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            ProgressView(value: state.progress)
                .tint(state.progress >= 0.9 ? .red : accent)

            latestRow(state, isPrivacy: isPrivacy)
            quickActionRow(isPrivacy: isPrivacy, accent: accent)
        }
    }

    private static func compactLockBanner(
        _ state: BudgetCycleAttributes.ContentState,
        isPrivacy: Bool,
        accent: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "chart.pie.fill")
                .foregroundStyle(accent)
            Text("\(money(state.safeToSpendToday, isPrivacy)) safe today")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Text("\(Int((state.progress * 100).rounded()))% used")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(state.progress >= 0.9 ? .red : .green)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    @ViewBuilder
    private static func latestRow(_ state: BudgetCycleAttributes.ContentState, isPrivacy: Bool) -> some View {
        HStack {
            if let title = state.latestTitle, let amount = state.latestAmount {
                Text("Latest: \(title)")
                Spacer(minLength: 6)
                Text((state.latestIsIncome == true ? "+" : "−") + money(amount, isPrivacy))
                    .foregroundStyle(state.latestIsIncome == true ? .green : .white)
            } else {
                Text("Spent \(money(state.totalSpent, isPrivacy)) this month")
                Spacer(minLength: 0)
            }
        }
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .foregroundStyle(.white.opacity(0.8))
        .monospacedDigit()
        .lineLimit(1)
    }

    private static func money(_ value: Double, _ isPrivacy: Bool) -> String {
        BudgetSharedBridge.formatCurrency(value, privacyHidden: isPrivacy)
    }

    // MARK: Dynamic Island

    private struct IslandDetail {
        var title: String
        var value: String
        var color: Color = .white
    }

    /// The middle of the expanded island: what you picked in Settings, or whatever matters most right now.
    private static func islandDetail(_ state: BudgetCycleAttributes.ContentState, isPrivacy: Bool) -> IslandDetail {
        let focus = LiveActivityLook.islandFocus()
        var bill: IslandDetail?
        if let name = state.nextBillName, let days = state.nextBillDays, focus == .nextBill || days <= 3 {
            bill = IslandDetail(title: days < 0 ? "BILL OVERDUE" : days == 0 ? "BILL TODAY" : "BILL IN \(days)D", value: name, color: .orange)
        }
        var latest: IslandDetail?
        if let title = state.latestTitle, let amount = state.latestAmount {
            let isIncome = state.latestIsIncome == true
            latest = IslandDetail(
                title: title.uppercased(),
                value: (isIncome ? "+" : "−") + money(amount, isPrivacy),
                color: isIncome ? .green : .white
            )
        }
        let spent = IslandDetail(title: "SPENT TODAY", value: money(state.todaySpend, isPrivacy))
        switch focus {
        case .automatic: return bill ?? latest ?? spent
        case .latest: return latest ?? spent
        case .spentToday: return spent
        case .nextBill: return bill ?? spent
        }
    }

    /// Interactive buttons shared by the expanded Dynamic Island and the Lock Screen banner.
    /// Both run LiveActivityIntents, which execute in the app process and update the activity in place.
    private static func quickActionRow(isPrivacy: Bool, accent: Color) -> some View {
        HStack(spacing: 8) {
            if let entry = BudgetSharedBridge.loadSnapshot().quickEntries?.first {
                Button(intent: LiveActivityQuickLogIntent(entry: entry)) {
                    Label("\(entry.title) \(compactIslandCurrency(entry.amount, privacyHidden: isPrivacy))", systemImage: entry.icon)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .tint(accent)
            } else if let url = URL(string: "budgetapp://tab/add") {
                Link(destination: url) {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(accent.opacity(0.22), in: .capsule)
                }
            }

            Button(intent: LiveActivityPrivacyToggleIntent(isHidden: !isPrivacy)) {
                Label(isPrivacy ? "Show" : "Hide", systemImage: isPrivacy ? "eye.fill" : "eye.slash.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .tint(.white.opacity(0.85))
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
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

struct ClockTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClockTimerAttributes.self) { context in
            let state = context.state
            let accent = state.accentGlowHex.flatMap { Color(hexString: $0) }
                ?? Color(red: 0.753, green: 0.518, blue: 0.988)
            let isLiveCountdown = state.isRunning && state.endDate > Date()
            let now = Date()

            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.22))
                            .frame(width: 34, height: 34)
                        Image(systemName: state.isRunning ? "timer" : "pause.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.label.uppercased())
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(accent)
                            .tracking(0.6)
                        Text(state.isRunning ? "RUNNING TIMER" : "PAUSED")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)

                    if isLiveCountdown {
                        Text(timerInterval: now...state.endDate, countsDown: true)
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    } else {
                        Text(Self.formatSeconds(state.remainingWhenPaused))
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    }
                }

                ProgressView(value: state.progress)
                    .tint(state.isRunning ? accent : .orange)
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.04, green: 0.02, blue: 0.09))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "budgetapp://tool/clock"))
        } dynamicIsland: { context in
            let state = context.state
            let accent = state.accentGlowHex.flatMap { Color(hexString: $0) }
                ?? Color(red: 0.753, green: 0.518, blue: 0.988)
            let isLiveCountdown = state.isRunning && state.endDate > Date()
            let now = Date()

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: state.isRunning ? "timer" : "pause.circle.fill")
                            .foregroundStyle(accent)
                        Text(state.label)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if isLiveCountdown {
                        Text(timerInterval: now...state.endDate, countsDown: true)
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                    } else {
                        Text(Self.formatSeconds(state.remainingWhenPaused))
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        ProgressView(value: state.progress)
                            .tint(state.isRunning ? accent : .orange)
                        HStack {
                            Text(state.isRunning ? "Tap to open Clock Studio" : "Timer paused")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("BUDget Clock")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: state.isRunning ? "timer" : "pause.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(state.isRunning ? accent : .orange)
            } compactTrailing: {
                if isLiveCountdown {
                    Text(timerInterval: now...state.endDate, countsDown: true)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(minWidth: 36)
                } else {
                    Text(Self.formatSeconds(state.remainingWhenPaused))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
            } minimal: {
                Image(systemName: state.isRunning ? "timer" : "pause.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(state.isRunning ? accent : .orange)
            }
            .widgetURL(URL(string: "budgetapp://tool/clock"))
            .keylineTint(accent)
        }
    }

    private static func formatSeconds(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
#endif

// MARK: - Control Center & Action Button Controls

struct QuickLogControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.QuickLogControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: QuickLogControlValueProvider()) { entry in
            ControlWidgetButton(action: QuickLogExpenseWidgetIntent(entry: entry)) {
                Label(entry.amount > 0 ? "\(entry.title) \(BudgetSharedBridge.formatCurrency(entry.amount))" : entry.title, systemImage: entry.icon)
            } actionLabel: { isRunning in
                Text(isRunning ? "Logging…" : entry.title)
            }
        }
        .displayName("Quick Log")
        .description("Logs your first quick button. Choose it in BUDget → Settings.")
    }
}

struct QuickLogControlValueProvider: ControlValueProvider {
    var previewValue: WidgetQuickEntry { WidgetQuickEntry(title: "Quick Log", amount: 0, categoryName: nil, icon: "plus.circle.fill") }

    func currentValue() async throws -> WidgetQuickEntry {
        BudgetSharedBridge.loadSnapshot().quickEntries?.first
            ?? WidgetQuickEntry(title: "Set in BUDget", amount: 0, categoryName: nil, icon: "plus.circle.fill")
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

struct OpenClockControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenClockControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetToolControlIntent(toolSlug: "clock")) {
                Label("Clock & Timers", systemImage: "timer")
            }
        }
        .displayName("Clock & Timers")
        .description("Open BUDget Clock Studio & Pomodoro timers.")
    }
}

struct OpenCalculatorControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenCalculatorControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetToolControlIntent(toolSlug: "calculator")) {
                Label("Calculator Pro", systemImage: "function")
            }
        }
        .displayName("Calculator & FX Pro")
        .description("Open Calculator Pro, graphing & live currency converter.")
    }
}

struct OpenNotesControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenNotesControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetToolControlIntent(toolSlug: "notes")) {
                Label("Notes Studio", systemImage: "note.text")
            }
        }
        .displayName("Notes Studio")
        .description("Open Notes Studio checklists & locked notes.")
    }
}

struct OpenPasswordVaultControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenPasswordVaultControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetToolControlIntent(toolSlug: "passwords")) {
                Label("Password Vault", systemImage: "key.viewfinder")
            }
        }
        .displayName("Password Vault")
        .description("Open your encrypted logins & 2FA authenticator codes.")
    }
}

struct VPNShieldControlValueProvider: ControlValueProvider {
    var previewValue: Bool { true }

    func currentValue() async throws -> Bool {
        BudgetSharedBridge.isVPNShieldActive()
    }
}

struct ToggleVPNShieldControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.VPNShieldControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: Self.kind,
            provider: VPNShieldControlValueProvider()
        ) { isActive in
            ControlWidgetToggle(
                "VPN & DNS Shield",
                isOn: isActive,
                action: ToggleVPNShieldControlIntent()
            ) { isOn in
                Label(
                    isOn ? "Protected" : "Shield Off",
                    systemImage: isOn ? "network.badge.shield.half.filled" : "shield.slash"
                )
            }
        }
        .displayName("VPN & DNS Shield")
        .description("Toggle BUDget Encrypted DNS & VPN Shield from Control Center.")
    }
}

struct OpenCheckoutControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenCheckoutControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetRouteControlIntent(routeSlug: "checkout")) {
                Label("Register Checkout", systemImage: "creditcard.and.123")
            }
        }
        .displayName("At-the-Register Checkout")
        .description("Launch best card recommendation and loyalty barcode at checkout.")
    }
}

struct OpenSearchControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenSearchControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetRouteControlIntent(routeSlug: "search")) {
                Label("Search BUDget", systemImage: "magnifyingglass")
            }
        }
        .displayName("Search BUDget (⌘K)")
        .description("Search tools, bills, loyalty passes, and quick actions immediately.")
    }
}

struct OpenWrappedControlWidget: ControlWidget {
    static let kind = "ca.sheridancollege.BudgetApp.OpenWrappedControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBUDgetRouteControlIntent(routeSlug: "wrapped")) {
                Label("BUDget Wrapped", systemImage: "sparkles.tv.fill")
            }
        }
        .displayName("BUDget Wrapped")
        .description("Open your interactive monthly financial story & streak recap.")
    }
}

